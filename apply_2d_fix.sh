#!/bin/bash
TARGET="rtl/noc/noc_ring/dut_sync/router/lookahead_router.sv"

perl -pi.bak -0777 -e 's/(noc::direction_t result;\s*)(int unsigned dst_clamped = int.*dst\.x.*noc::kRingSize;)/$1\n        int unsigned dx = int'\''(dst.x);\n        int unsigned dy = int'\''(dst.y);\n        int unsigned dst_ring_id = (dx * `CFG_YLEN) + ((dx % 2 == 1) ? (`CFG_YLEN - 1 - dy) : dy);\n\n        int unsigned dst_clamped = dst_ring_id % noc::kRingSize;/s' "$TARGET"

echo "Patched lookahead_router.sv! Please manually apply to the multicast and lookahead files."
