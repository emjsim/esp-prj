// Compute next YX positional routing for a 2D mesh NoC
//
// This module determines the next routing direction (lookahead) for the current flit.
// First the coordinates of the next hop are determined based on the routing direction
// encoded in the header flit. Next, the routing direction is updated based on the
// coordinates of the destination router.
// Packets are routed first west or east (X axis), then north or south (Y axis).
// The YX positional routing is proven to be deadlock free.
//
// There is no delay from inputs destination and current_routing to output next_routing.
// Conversely, to improve timing, the local position input is sampled, thus there is a one-cycle
// delay from input position to output next_routing. Note, however, that position is supposed to be
// a static input after initialization, because it encodes the position of the router on the mesh.
//
// Interface
//
// * Inputs
// - clk: clock.
// - position: static input that encodes the x,y coordinates of the router on the mesh.
// - destination: x,y coordinates of the destination router.
// - current_routing: one-hot encoded routing direction for the current hop.
//
// * Outputs
// - next_routing: one-hot encoded routing direction for the next hop.
//

module lookahead_routing (
    input logic clk,
    input noc::xy_t position,        // static input for current router's position (tile)
    input noc::xy_t destination,     // destination coordinates
    input noc::direction_t current_routing, // current routing direction
    output noc::direction_t next_routing  // next hop direction
);

    // Function to compute next routing direction based on ring topology.
    // Clamp destination to kRingSize to handle out-of-range header IDs.
    function automatic noc::direction_t routing(input noc::xy_t next_position,
                                                input noc::xy_t destination,
                                                input noc::direction_t current_routing);
        int unsigned next_clamped = int'(next_position.x) % noc::kRingSize;
        int unsigned dst_clamped  = int'(destination.x)    % noc::kRingSize;
        if (next_clamped == dst_clamped)
            routing = noc::goLocal;
        else
            routing = current_routing;
    endfunction

    // Compute next position for each port (East, West, and Local directions)
    noc::xy_t [1:0] next_position_d, next_position_q;
    
    // East (Clockwise) movement
//    assign next_position_d[noc::kEastPort].x = position.x + 1'b1;  // Move to the next tile (East in the ring)
    //assign next_position_d[noc::kEastPort].y = position.y;         // y-coordinate remains the same

    // West (Counter-clockwise) movement
//    assign next_position_d[noc::kWestPort].x = position.x - 1'b1;  // Move to the previous tile (West in the ring)
    //assign next_position_d[noc::kWestPort].y = position.y;         // y-coordinate remains the same

    // Local movement (when already at the destination)
    //assign next_position_d.x = position.x;         // Stay at the current tile
    //assign next_position_d.y = position.y;         // y-coordinate remains the same
assign next_position_d[noc::kEastPort].x = (position.x + 1) % noc::kRingSize;
assign next_position_d[noc::kWestPort].x = (position.x + noc::kRingSize - 1) % noc::kRingSize;

    always_ff @(posedge clk) begin
        next_position_q <= next_position_d;
    end

    always_comb begin
        // Routing decision based on current direction (East, West, or Local)
        unique case (current_routing)
            noc::goEast:  next_routing = routing(next_position_q[noc::kEastPort], destination, current_routing);
            noc::goWest:  next_routing = routing(next_position_q[noc::kWestPort], destination, current_routing);
            noc::goLocal: next_routing = noc::goLocal;  // Packet already at destination; deliver locally
            default:      next_routing = noc::goLocal;  // Invalid routing (e.g. 011) — clamp to local
        endcase
    end

`ifndef SYNTHESIS
    // Uncomment for per-flit lookahead debug (very verbose):
    // always_ff @(posedge clk) begin
    //     if (|current_routing && current_routing != noc::goLocal)
    //         $display("%0t [LKAHD] pos=%0d dst=%0d cur=%b next=%b next_east_x=%0d next_west_x=%0d kRing=%0d",
    //                  $time, position.x, destination.x,
    //                  current_routing, next_routing,
    //                  next_position_q[noc::kEastPort].x,
    //                  next_position_q[noc::kWestPort].x,
    //                  noc::kRingSize);
    // end
`endif

endmodule

