import os
import re

router_dir = "platform_build/rtl/noc/noc_ring/dut_sync/router"

# 1. Fix Wrapper (Ground position.y)
wrap_file = os.path.join(router_dir, "lookahead_router_wrapper.sv")
with open(wrap_file, "r") as f:
    wrap = f.read()
wrap = wrap.replace("//assign position.y = CONST_localy;", "assign position.y = '0;")
with open(wrap_file, "w") as f:
    f.write(wrap)

# 2. Fix Unicast Router (Convert ONLY dst, leave pos alone)
uni_file = os.path.join(router_dir, "lookahead_router.sv")
with open(uni_file, "r") as f:
    uni = f.read()
uni = re.sub(
    r"int unsigned dst_clamped = int'\(dst\.x\) % noc::kRingSize;",
    r"int unsigned dx = int'(dst.x);\n        int unsigned dy = int'(dst.y);\n        int unsigned dst_ring_id = (dx * `CFG_YLEN) + ((dx % 2 == 1) ? (`CFG_YLEN - 1 - dy) : dy);\n        int unsigned dst_clamped = dst_ring_id % noc::kRingSize;",
    uni
)
with open(uni_file, "w") as f:
    f.write(uni)

# 3. Fix Multicast Router (Remove scrambling of pos.x)
mcast_file = os.path.join(router_dir, "lookahead_router_multicast.sv")
with open(mcast_file, "r") as f:
    mcast = f.read()
# Revert pos scrambling in both the function and the invalidation block
mcast = re.sub(
    r"int unsigned px = int'\((pos|position)\.x\);\s*int unsigned py = int'\(\1\.y\);\s*int unsigned pos_id = \(px \* `CFG_YLEN\) \+ \(\(px % 2 == 1\) \? \(`CFG_YLEN - 1 - py\) : py\);\s*int unsigned pos_clamped = pos_id % noc::kRingSize;",
    r"int unsigned pos_clamped = int'(\1.x) % noc::kRingSize;",
    mcast
)
with open(mcast_file, "w") as f:
    f.write(mcast)

# 4. Fix Multicast Routing Logic (Remove scrambling of position.x)
mlogic_file = os.path.join(router_dir, "lookahead_routing_multicast.sv")
with open(mlogic_file, "r") as f:
    mlogic = f.read()
mlogic = re.sub(
    r"int unsigned px = int'\(position\.x\);\s*int unsigned py = int'\(position\.y\);\s*pos_id = \(px \* `CFG_YLEN\) \+ \(\(px % 2 == 1\) \? \(`CFG_YLEN - 1 - py\) : py\);\s*pos_clamped = pos_id % noc::kRingSize;",
    r"pos_clamped = int'(position.x) % noc::kRingSize;",
    mlogic
)
with open(mlogic_file, "w") as f:
    f.write(mlogic)

print("Perfected 1D routing logic applied successfully!")
