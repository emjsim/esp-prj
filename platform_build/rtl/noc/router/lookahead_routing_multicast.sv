// Compute next-hop lookahead routing for a Hamiltonian Ring NoC (multicast).
//
// For each active destination in the val[] bitmap, the module checks whether
// the next hop in the current travel direction (West or East) is one of those
// destinations.  If so, it signals goLocal so the next router delivers.
// Otherwise the current direction is preserved.
//
// The output next_routing is a single one-hot direction_t.  When one or more
// active destinations match the next-hop ring ID the output is goLocal;
// otherwise it equals current_routing (the flit keeps traveling in the same
// direction).  When no destinations are active the output is current_routing
// (transparent pass-through).
//
// Interface
//
// * Inputs
// - clk:             clock (used only by simulation assertions).
// - position:        static ring ID of this router (.x field only).
// - destination:     array of DEST_SIZE destination ring IDs (.x field only).
// - val:             DEST_SIZE-bit bitmap; bit i=1 means destination[i] is active.
// - current_routing: one-hot direction currently encoded in the head flit.
//
// * Outputs
// - next_routing: one-hot direction to write into the head flit for the
//                 next router.
//

module lookahead_routing_multicast #(
    parameter int DEST_SIZE = 6
) (
    input  logic                        clk,
    input  noc::xy_t                    position,         // .x only
    input  noc::xy_t [0:DEST_SIZE-1]   destination,      // .x only
    input  logic        [DEST_SIZE-1:0] val,              // active-destination bitmap
    input  noc::direction_t             current_routing,  // go_west / go_east / go_local
    output noc::direction_t             next_routing      // one-hot result
);

    typedef logic [noc::xWidth-1:0] x_t;

    // -------------------------------------------------------------------------
    // Next-hop ring IDs (combinational — position is static after reset)
    // -------------------------------------------------------------------------
    x_t next_west_x;
    x_t next_east_x;

    assign next_west_x = x_t'((position.x + noc::kRingSize - 1) % noc::kRingSize);
    assign next_east_x = x_t'((position.x + 1)                  % noc::kRingSize);

    // -------------------------------------------------------------------------
    // Multicast match: is any active destination the next-hop in travel direction?
    // -------------------------------------------------------------------------
    logic any_val, any_match_w, any_match_e, any_match;

    always_comb begin
        any_val     = |val;
        any_match_w = 1'b0;
        any_match_e = 1'b0;

        for (int i = 0; i < DEST_SIZE; i++) begin
            if (val[i]) begin
                if (destination[i].x == next_west_x) any_match_w = 1'b1;
                if (destination[i].x == next_east_x) any_match_e = 1'b1;
            end
        end

        unique case (1'b1)
            current_routing.go_west : any_match = any_match_w;
            current_routing.go_east : any_match = any_match_e;
            default                 : any_match = 1'b0;  // local/idle
        endcase
    end

    // -------------------------------------------------------------------------
    // Routing decision
    // -------------------------------------------------------------------------
    always_comb begin
        if (any_match) begin
            next_routing = noc::goLocal;      // next router delivers
        end else begin
            next_routing = current_routing;   // keep traveling / transparent
        end
    end

//------------------------------------------------------------------------------
// Assertions (simulation only)
//------------------------------------------------------------------------------
`ifndef SYNTHESIS

    function automatic bit is_west (input noc::direction_t d); return d.go_west;  endfunction
    function automatic bit is_east (input noc::direction_t d); return d.go_east;  endfunction
    function automatic bit is_local(input noc::direction_t d); return d.go_local; endfunction

    property p_bounds_position; @(posedge clk) (position.x < noc::kRingSize); endproperty
    a_bounds_position: assert property (p_bounds_position)
      else $error("lookahead_routing_mc: position.x=%0d out of range [0..%0d]",
                  position.x, noc::kRingSize-1);

    for (genvar di = 0; di < DEST_SIZE; di++) begin : gen_bounds_dest
        property p_bounds_dest; @(posedge clk)
            (!val[di]) or (destination[di].x < noc::kRingSize);
        endproperty
        a_bounds_dest: assert property (p_bounds_dest)
          else $error("lookahead_routing_mc: destination[%0d].x=%0d out of range [0..%0d]",
                      di, destination[di].x, noc::kRingSize-1);
    end

    property p_curr_dir_legal; @(posedge clk)
        (is_west(current_routing) or is_east(current_routing) or is_local(current_routing))
        and $onehot0(current_routing);
    endproperty
    a_curr_dir_legal: assert property (p_curr_dir_legal)
      else $error("lookahead_routing_mc: illegal current_routing=%b", current_routing);

    property p_next_onehot; @(posedge clk) $onehot0(next_routing); endproperty
    a_next_onehot: assert property (p_next_onehot)
      else $error("lookahead_routing_mc: next_routing not onehot0 (got %b)", next_routing);

    property p_local_when_match_w;
        @(posedge clk)
        ( is_west(current_routing) && any_val && any_match_w ) |-> is_local(next_routing);
    endproperty
    a_local_when_match_w: assert property (p_local_when_match_w)
      else $error("lookahead_routing_mc: expected goLocal on WEST match (pos_x=%0d nextW_x=%0d next=%b)",
                  position.x, next_west_x, next_routing);

    property p_local_when_match_e;
        @(posedge clk)
        ( is_east(current_routing) && any_val && any_match_e ) |-> is_local(next_routing);
    endproperty
    a_local_when_match_e: assert property (p_local_when_match_e)
      else $error("lookahead_routing_mc: expected goLocal on EAST match (pos_x=%0d nextE_x=%0d next=%b)",
                  position.x, next_east_x, next_routing);

    property p_keep_forward_w;
        @(posedge clk)
        ( is_west(current_routing) && any_val && !any_match_w ) |-> (next_routing == noc::goWest);
    endproperty
    a_keep_forward_w: assert property (p_keep_forward_w)
      else $error("lookahead_routing_mc: expected keep WEST (curr=%b) but next=%b",
                  current_routing, next_routing);

    property p_keep_forward_e;
        @(posedge clk)
        ( is_east(current_routing) && any_val && !any_match_e ) |-> (next_routing == noc::goEast);
    endproperty
    a_keep_forward_e: assert property (p_keep_forward_e)
      else $error("lookahead_routing_mc: expected keep EAST (curr=%b) but next=%b",
                  current_routing, next_routing);

    property p_passthrough_when_no_val; @(posedge clk)
        (!any_val) |-> (next_routing == current_routing);
    endproperty
    a_passthrough_when_no_val: assert property (p_passthrough_when_no_val)
      else $error("lookahead_routing_mc: no destinations, but next(%b) != current(%b)",
                  next_routing, current_routing);

    initial begin
        if (noc::kRingSize <= 1) $fatal(1, "kRingSize must be > 1 for a ring.");
    end

`endif  // ~SYNTHESIS

endmodule
