#!/bin/bash

echo "Patching noc_domain_socket.vhd..."
# 1. Update noc_domain_socket.vhd (Entity Declaration)
perl -pi.bak -0777 -e 's/(entity noc_domain_socket is\s*generic \()/$1\n    TILE_ID           : integer := 0;/s' rtl/sockets/sockets/noc_domain_socket.vhd

# 2. Update noc_domain_socket.vhd (Coordinate Math)
perl -pi -e 's/this_local_y <= tile_y\(tile_id\);/this_local_y <= tile_y\(TILE_ID\);/g' rtl/sockets/sockets/noc_domain_socket.vhd
perl -pi -e 's/this_local_x <= tile_x\(tile_id\);/this_local_x <= tile_x\(TILE_ID\);/g' rtl/sockets/sockets/noc_domain_socket.vhd
perl -pi -e 'if (/ring_id_int/ .. /this_ring_id/) { s/tile_x\(tile_id\)/tile_x\(TILE_ID\)/g; s/tile_y\(tile_id\)/tile_y\(TILE_ID\)/g; }' rtl/sockets/sockets/noc_domain_socket.vhd

echo "Patching tiles_pkg.vhd..."
# 3. Update tiles_pkg.vhd (Component Declaration)
if [ -f "rtl/tiles/tiles_pkg.vhd" ]; then
  perl -pi.bak -0777 -e 's/(component noc_domain_socket is\s*generic \()/$1\n    TILE_ID           : integer := 0;/s' rtl/tiles/tiles_pkg.vhd
fi

echo "Patching esp.vhd..."
# 4. Update esp.vhd (Component Instantiation)
if [ -f "rtl/tiles/esp.vhd" ]; then
  perl -pi.bak -0777 -e 's/(noc_domain_socket_i : noc_domain_socket\s*generic map \()/$1\n        TILE_ID           => i,/s' rtl/tiles/esp.vhd
fi

echo "Fix applied successfully! Original files backed up with .bak extensions."
