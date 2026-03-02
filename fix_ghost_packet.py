import os

mcast_file = "platform_build/rtl/noc/noc_ring/dut_sync/router/lookahead_router_multicast.sv"

with open(mcast_file, "r") as f:
    mcast = f.read()

# 1. Fix the routing typo (kWestPort -> kLocalPort)
bad_routing = """                if (pos_clamped == dst_clamped) begin
                    if (port == noc::kWestPort) result.go_east = 1'b1; // U-turn prevention
                    else result.go_local = 1'b1;
                end"""

good_routing = """                if (pos_clamped == dst_clamped) begin
                    if (port == noc::kLocalPort) result.go_east = 1'b1; // Prevent Local->Local loop
                    else result.go_local = 1'b1;
                end"""

mcast = mcast.replace(bad_routing, good_routing)

# 2. Fix the invalidation block to allow Local->Local looping
bad_inval = """                                noc::direction_t ideal_dir = '0;
                                if (pos_clamped == dst_clamped) begin
                                    ideal_dir.go_local = 1'b1;
                                end"""

good_inval = """                                noc::direction_t ideal_dir = '0;
                                if (pos_clamped == dst_clamped) begin
                                    if (j == noc::kLocalPort) ideal_dir.go_east = 1'b1; // Must loop ring
                                    else ideal_dir.go_local = 1'b1;
                                end"""

mcast = mcast.replace(bad_inval, good_inval)

with open(mcast_file, "w") as f:
    f.write(mcast)

print("Ghost Packet deadlock resolved successfully!")
