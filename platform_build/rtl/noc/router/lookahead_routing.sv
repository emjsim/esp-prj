// Compute next-hop routing for a Hamiltonian Ring NoC.
//
// This module implements lookahead routing for a bidirectional ring.  It is
// responsible for two distinct cases:
//
//   1. In-transit (current_routing == goEast or goWest):
//      A flit is already traveling in a fixed direction.  The module checks
//      whether the *next* router in that direction is the destination and,
//      if so, writes goLocal into the flit header so that the next router
//      delivers it.  Otherwise the direction is preserved unchanged.
//      Deadlock freedom is guaranteed because direction never reverses
//      mid-transit.
//
//   2. Injection (current_routing == goLocal):
//      A new packet originates at this tile.  The module computes the
//      clockwise (East) and counter-clockwise (West) hop counts to the
//      destination and selects the shorter path.  East wins on a tie.
//      If the destination is this tile, goLocal is kept.
//
// Timing note: 'position' is a static input (set once after reset).
// The registered next-hop IDs (next_*_x_q) keep modular arithmetic off
// the critical path for the in-transit cases.  The injection-case distance
// computation uses position combinationally; since position is static this
// adds no runtime timing pressure.
//
// Interface
//
// * Inputs
// - clk:             clock (used only to register next-hop positions).
// - position:        static ring ID of this router (noc::xy_t, .x field only).
// - destination:     destination ring ID from the head flit (noc::xy_t).
// - current_routing: one-hot direction encoded in the head flit (direction_t).
//
// * Outputs
// - next_routing: one-hot direction to write into the head flit for the
//                 next router.  Zero delay from destination/current_routing;
//                 one-cycle pipeline delay from position (static after reset).
//

module lookahead_routing (
    input  logic            clk,
    input  noc::xy_t        position,        // static: this router's ring ID
    input  noc::xy_t        destination,     // from head flit: destination ring ID
    input  noc::direction_t current_routing, // from head flit: current hop direction
    output noc::direction_t next_routing     // to head flit: direction for next router
);

    typedef logic [noc::xWidth-1:0] x_t;

    // -------------------------------------------------------------------------
    // Registered next-hop ring IDs.
    // 'position' is static, so _d and _q are identical after the first cycle.
    // Registering them keeps the (position + 1) % kRingSize adder off the
    // critical path for the goEast / goWest routing decisions.
    // -------------------------------------------------------------------------
    x_t next_east_x_d, next_east_x_q;  // ring ID of the East  (CW)  neighbor
    x_t next_west_x_d, next_west_x_q;  // ring ID of the West  (CCW) neighbor

    assign next_east_x_d = x_t'((position.x + 1)                  % noc::kRingSize);
    assign next_west_x_d = x_t'((position.x + noc::kRingSize - 1) % noc::kRingSize);

    always_ff @(posedge clk) begin
        next_east_x_q <= next_east_x_d;
        next_west_x_q <= next_west_x_d;
    end

    // -------------------------------------------------------------------------
    // Shortest-path distances from THIS router to the destination.
    // These are fully combinational and depend on the dynamic 'destination'
    // input.  They are only consumed in the goLocal (injection) case.
    //
    //   dist_east: clockwise  hop count  = (dst - src + N) % N
    //   dist_west: counter-CW hop count  = (src - dst + N) % N
    //
    // Invariant: dist_east + dist_west == kRingSize, unless both == 0
    // (destination is this tile).
    // -------------------------------------------------------------------------
    x_t dist_east, dist_west;

    assign dist_east = x_t'((destination.x - position.x + noc::kRingSize) % noc::kRingSize);
    assign dist_west = x_t'((position.x - destination.x + noc::kRingSize) % noc::kRingSize);

    // -------------------------------------------------------------------------
    // Routing decision
    // -------------------------------------------------------------------------
    always_comb begin
        unique case (current_routing)

            // -- Case 1: flit traveling clockwise (East) ----------------------
            // Deliver locally if the East neighbor is the destination;
            // otherwise keep traveling East.
            noc::goEast: begin
                if (next_east_x_q == destination.x)
                    next_routing = noc::goLocal;
                else
                    next_routing = noc::goEast;
            end

            // -- Case 2: flit traveling counter-clockwise (West) --------------
            // Deliver locally if the West neighbor is the destination;
            // otherwise keep traveling West.
            noc::goWest: begin
                if (next_west_x_q == destination.x)
                    next_routing = noc::goLocal;
                else
                    next_routing = noc::goWest;
            end

            // -- Case 3: injection from local port ----------------------------
            // Packet originates here.  Choose the shorter path using the
            // dist_east / dist_west hop counts.
            //
            //   dist_east == 0  →  destination is this tile, stay local
            //   dist_east <= dist_west  →  CW path shorter (or equal tie) → East
            //   otherwise               →  CCW path shorter               → West
            noc::goLocal: begin
                if (dist_east == '0)
                    next_routing = noc::goLocal;     // destination is this tile
                else if (dist_east <= dist_west)
                    next_routing = noc::goEast;      // clockwise (CW) path wins
                else
                    next_routing = noc::goWest;      // counter-clockwise (CCW) path wins
            end

            // -- Catch-all (should never fire for legal one-hot inputs) -------
            default: next_routing = noc::goLocal;

        endcase
    end

endmodule
