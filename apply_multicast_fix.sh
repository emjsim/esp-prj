#!/bin/bash

ROUTER_DIR="platform_build/rtl/noc/noc_ring/dut_sync/router"

# 1. Patch lookahead_router_multicast.sv
if [ -f "$ROUTER_DIR/lookahead_router_multicast.sv" ]; then
  perl -pi.bak -0777 -e 's/(noc::direction_t result;\s*)(int unsigned dst_clamped = int.*dst\.x.*noc::kRingSize;)/$1\n        int unsigned dx = int'\''(dst.x);\n        int unsigned dy = int'\''(dst.y);\n        int unsigned dst_ring_id = (dx * `CFG_YLEN) + ((dx % 2 == 1) ? (`CFG_YLEN - 1 - dy) : dy);\n\n        int unsigned dst_clamped = dst_ring_id % noc::kRingSize;/s' "$ROUTER_DIR/lookahead_router_multicast.sv"
  echo "Patched lookahead_router_multicast.sv"
fi

# 2. Patch lookahead_routing.sv
if [ -f "$ROUTER_DIR/lookahead_routing.sv" ]; then
  perl -pi.bak -0777 -e 's/(int unsigned dst_clamped = int.*destination\.x.*noc::kRingSize;)/int unsigned dx = int'\''(destination.x);\n    int unsigned dy = int'\''(destination.y);\n    int unsigned dst_ring_id = (dx * `CFG_YLEN) + ((dx % 2 == 1) ? (`CFG_YLEN - 1 - dy) : dy);\n\n    int unsigned dst_clamped = dst_ring_id % noc::kRingSize;/s' "$ROUTER_DIR/lookahead_routing.sv"
  echo "Patched lookahead_routing.sv"
fi

# 3. Patch lookahead_routing_multicast.sv
if [ -f "$ROUTER_DIR/lookahead_routing_multicast.sv" ]; then
  perl -pi.bak -0777 -e 's/(int unsigned dst_clamped = int.*destination\.x.*noc::kRingSize;)/int unsigned dx = int'\''(destination.x);\n    int unsigned dy = int'\''(destination.y);\n    int unsigned dst_ring_id = (dx * `CFG_YLEN) + ((dx % 2 == 1) ? (`CFG_YLEN - 1 - dy) : dy);\n\n    int unsigned dst_clamped = dst_ring_id % noc::kRingSize;/s' "$ROUTER_DIR/lookahead_routing_multicast.sv"
  echo "Patched lookahead_routing_multicast.sv"
fi

echo "Multicast and lookahead fixes applied successfully!"
