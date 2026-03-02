import os

router_dir = "platform_build/rtl/noc/noc_ring/dut_sync/router"

# 1. OVERWRITE lookahead_routing_multicast.sv
routing_file = os.path.join(router_dir, "lookahead_routing_multicast.sv")
routing_content = """`include "esp_global.svh"
module lookahead_routing_multicast #(
    parameter integer DEST_SIZE = 6
) (
    input logic clk,
    input noc::xy_t position,
    input noc::xy_t [0:DEST_SIZE-1] destination,
    input logic [DEST_SIZE-1:0] val,
    input noc::direction_t current_routing,
    output noc::direction_t next_routing
);
    int unsigned pos_id;
    int unsigned pos_clamped;
    always_comb begin
        int unsigned px = int'(position.x);
        int unsigned py = int'(position.y);
        pos_id = (px * `CFG_YLEN) + ((px % 2 == 1) ? (`CFG_YLEN - 1 - py) : py);
        pos_clamped = pos_id % noc::kRingSize;
    end

    int unsigned next_ring_id;
    always_comb begin
        next_ring_id = pos_clamped; 
        if (current_routing.go_east)
            next_ring_id = (pos_clamped + 1) % noc::kRingSize;
        else if (current_routing.go_west)
            next_ring_id = (pos_clamped - 1 + noc::kRingSize) % noc::kRingSize;
    end

    int unsigned next_ring_id_q;
    always_ff @(posedge clk) begin
        next_ring_id_q <= next_ring_id;
    end

    noc::direction_t [DEST_SIZE-1:0] routing_paths;
    always_comb begin
        next_routing = '0;
        for (int dest_num = 0; dest_num < DEST_SIZE; dest_num++) begin
            routing_paths[dest_num] = '0;
            if (val[dest_num]) begin
                int unsigned dx = int'(destination[dest_num].x);
                int unsigned dy = int'(destination[dest_num].y);
                int unsigned dst_id = (dx * `CFG_YLEN) + ((dx % 2 == 1) ? (`CFG_YLEN - 1 - dy) : dy);
                int unsigned dst_clamped = dst_id % noc::kRingSize;

                if (next_ring_id_q == dst_clamped) begin
                    routing_paths[dest_num].go_local = 1'b1;
                end else begin
                    int unsigned de = (dst_clamped - next_ring_id_q + noc::kRingSize) % noc::kRingSize;
                    int unsigned dw = (next_ring_id_q - dst_clamped + noc::kRingSize) % noc::kRingSize;
                    if (de <= dw) routing_paths[dest_num].go_east = 1'b1;
                    else routing_paths[dest_num].go_west = 1'b1;
                end
            end
            next_routing |= routing_paths[dest_num];
        end
    end
endmodule
"""
with open(routing_file, "w") as f:
    f.write(routing_content)

# 2. INJECT sanitize_mcast_routing into lookahead_router_multicast.sv
router_file = os.path.join(router_dir, "lookahead_router_multicast.sv")
with open(router_file, "r") as f:
    r_content = f.read()

func_to_add = """
    function automatic noc::direction_t sanitize_mcast_routing(
        input header_t hdr,
        input noc::xy_t pos,
        input int port);

        int unsigned px = int'(pos.x);
        int unsigned py = int'(pos.y);
        int unsigned pos_id = (px * `CFG_YLEN) + ((px % 2 == 1) ? (`CFG_YLEN - 1 - py) : py);
        int unsigned pos_clamped = pos_id % noc::kRingSize;
        noc::direction_t result = '0;

        for (int i = 0; i < DEST_SIZE; i++) begin
            if (hdr.info.val[i]) begin
                int unsigned dx;
                int unsigned dy;
                if (i == 0) begin
                    dx = int'(hdr.info.destination.x);
                    dy = int'(hdr.info.destination.y);
                end else begin
                    dx = int'(hdr.info.destination_arr[i-1].x);
                    dy = int'(hdr.info.destination_arr[i-1].y);
                end
                
                int unsigned dst_id = (dx * `CFG_YLEN) + ((dx % 2 == 1) ? (`CFG_YLEN - 1 - dy) : dy);
                int unsigned dst_clamped = dst_id % noc::kRingSize;

                if (pos_clamped == dst_clamped) begin
                    if (port == noc::kWestPort) result.go_east = 1'b1; // U-turn prevention
                    else result.go_local = 1'b1;
                end else begin
                    int unsigned de = (dst_clamped - pos_clamped + noc::kRingSize) % noc::kRingSize;
                    int unsigned dw = (pos_clamped - dst_clamped + noc::kRingSize) % noc::kRingSize;
                    noc::direction_t single_res = '0;
                    if (de <= dw) single_res.go_east = 1'b1;
                    else single_res.go_west = 1'b1;

                    // Transit port U-turn prevention
                    if (port == noc::kEastPort && single_res.go_east) begin
                        single_res.go_east = 1'b0; single_res.go_west = 1'b1;
                    end else if (port == noc::kWestPort && single_res.go_west) begin
                        single_res.go_west = 1'b0; single_res.go_east = 1'b1;
                    end
                    result |= single_res;
                end
            end
        end
        return result;
    endfunction
"""

if "sanitize_mcast_routing" not in r_content:
    r_content = r_content.replace("    state_t [4:0] state;", func_to_add + "\n    state_t [4:0] state;")
    r_content = r_content.replace("saved_routing_request[g_i] <= fifo_head[g_i].header.routing;", "saved_routing_request[g_i] <= sanitize_mcast_routing(fifo_head[g_i].header, position, g_i);")
    r_content = r_content.replace("fifo_head[g_i].header.routing :", "sanitize_mcast_routing(fifo_head[g_i].header, position, g_i) :")

# Replace the 2D North/South/East/West invalidation block completely
start_marker = "// invalidate destinations that are no longer on the current multicast path"
end_marker = "fifo_head_routing[g_i] = fifo_head_temp[g_i][j].header.preamble.head"
start_idx = r_content.find(start_marker)
end_idx = r_content.find(end_marker)

if start_idx != -1 and end_idx != -1:
    new_inval = """// 1D Hamiltonian Ring Invalidation
                        int unsigned px = int'(position.x);
                        int unsigned py = int'(position.y);
                        int unsigned pos_id = (px * `CFG_YLEN) + ((px % 2 == 1) ? (`CFG_YLEN - 1 - py) : py);
                        int unsigned pos_clamped = pos_id % noc::kRingSize;

                        for (int index = 0; index < DEST_SIZE; index++) begin
                            if (fifo_head[j].header.info.val[index]) begin
                                int unsigned dx;
                                int unsigned dy;
                                if (index == 0) begin
                                    dx = int'(fifo_head[j].header.info.destination.x);
                                    dy = int'(fifo_head[j].header.info.destination.y);
                                end else begin
                                    dx = int'(fifo_head[j].header.info.destination_arr[index-1].x);
                                    dy = int'(fifo_head[j].header.info.destination_arr[index-1].y);
                                end

                                int unsigned dst_id = (dx * `CFG_YLEN) + ((dx % 2 == 1) ? (`CFG_YLEN - 1 - dy) : dy);
                                int unsigned dst_clamped = dst_id % noc::kRingSize;

                                noc::direction_t ideal_dir = '0;
                                if (pos_clamped == dst_clamped) begin
                                    ideal_dir.go_local = 1'b1;
                                end else begin
                                    int unsigned de = (dst_clamped - pos_clamped + noc::kRingSize) % noc::kRingSize;
                                    int unsigned dw = (pos_clamped - dst_clamped + noc::kRingSize) % noc::kRingSize;
                                    if (de <= dw) ideal_dir.go_east = 1'b1;
                                    else ideal_dir.go_west = 1'b1;
                                    
                                    if (j == noc::kEastPort && ideal_dir.go_east) begin
                                        ideal_dir.go_east = 1'b0; ideal_dir.go_west = 1'b1;
                                    end else if (j == noc::kWestPort && ideal_dir.go_west) begin
                                        ideal_dir.go_west = 1'b0; ideal_dir.go_east = 1'b1;
                                    end
                                end

                                if (noc::int2noc_port(g_i) == noc::kEastPort && !ideal_dir.go_east)
                                    fifo_head_temp[g_i][j].header.info.val[index] = 0;
                                else if (noc::int2noc_port(g_i) == noc::kWestPort && !ideal_dir.go_west)
                                    fifo_head_temp[g_i][j].header.info.val[index] = 0;
                                else if (noc::int2noc_port(g_i) == noc::kLocalPort && !ideal_dir.go_local)
                                    fifo_head_temp[g_i][j].header.info.val[index] = 0;
                                else if (noc::int2noc_port(g_i) == noc::kNorthPort || noc::int2noc_port(g_i) == noc::kSouthPort)
                                    fifo_head_temp[g_i][j].header.info.val[index] = 0;
                            end
                        end
                        """
    r_content = r_content[:start_idx] + new_inval + r_content[end_idx:]

with open(router_file, "w") as f:
    f.write(r_content)
print("Multicast files successfully converted to 1D Ring Logic.")
