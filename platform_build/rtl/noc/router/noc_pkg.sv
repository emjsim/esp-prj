// This package defines constants, data types and functions for the Ring NoC.
// Unlike the logic_reference version, grid dimensions are NOT hardcoded here.
// They are pulled from esp_global.svh, which the ESP build system generates
// from esp_defconfig (CONFIG_NOC_COLS -> MAX_X, CONFIG_NOC_ROWS -> MAX_Y).
`include "esp_global.svh"

package noc;

    //
    // Configuration parameters
    //

    // Physical grid dimensions (platform maximum, used for array sizing).
    parameter int unsigned xMax = `MAX_X;
    parameter int unsigned yMax = `MAX_Y;

    // Actual configured tile count for this SoC instance.
    // Mirrors socmap.vhd CFG_TILES_NUM = CFG_XLEN * CFG_YLEN.
    // CFG_XLEN and CFG_YLEN are emitted by socmap_gen.py into esp_global.svh.
    parameter int unsigned kRingSize = `CFG_XLEN * `CFG_YLEN;

    // Message Type
    parameter int unsigned messageTypeWidth = 5;

    //
    // Direction constants, types and functions
    //
    // Ring topology has exactly 3 active ports per router:
    //   West  (CCW, index 0) | East (CW, index 1) | Local (index 2)
    // Bit layout of the 3-bit Ports vector: [2]=Local [1]=East [0]=West
    //

    // Router ports enable (3-bit)
    parameter bit [2:0] AllPorts              = 3'b111;  // West + East + Local
    parameter bit [2:0] TopLeftRouterPorts    = 3'b110;  // East + Local (no West)
    parameter bit [2:0] TopRightRouterPorts   = 3'b101;  // West + Local (no East)
    parameter bit [2:0] BottomLeftRouterPorts = 3'b110;  // East + Local (no West)
    parameter bit [2:0] BottomRightRouterPorts= 3'b101;  // West + Local (no East)

    // Port index type.
    // IMPORTANT: kWestPort=0 and kEastPort=1 are also used as direct array
    // indices into the 2-element next_position_d/q arrays in lookahead_routing.sv.
    // Do NOT reorder them.
    typedef enum logic [2:0] {
        kWestPort  = 3'd0,  // Counter-clockwise
        kEastPort  = 3'd1,  // Clockwise
        kLocalPort = 3'd2   // Local tile port
    } noc_port_t;

    // One-hot routing direction.
    // Packed layout (MSB→LSB): go_local[2] | go_east[1] | go_west[0]
    // This matches the VHDL nocpackage.vhd bit assignments:
    //   HEADER_ROUTE_W=0, HEADER_ROUTE_E=1, HEADER_ROUTE_L=2
    typedef struct packed {
        logic go_local;
        logic go_east;
        logic go_west;
    } direction_t;

    function automatic direction_t get_onehot_port(input noc_port_t port);
        get_onehot_port.go_west  = (port == kWestPort);
        get_onehot_port.go_east  = (port == kEastPort);
        get_onehot_port.go_local = (port == kLocalPort);
    endfunction

    function automatic noc_port_t get_direction(input direction_t direction);
        if      (direction.go_east)  return kEastPort;
        else if (direction.go_west)  return kWestPort;
        else if (direction.go_local) return kLocalPort;
        else                         return kEastPort;
    endfunction

    function automatic noc_port_t int2noc_port(input int i);
        case (i)
            0:       return kWestPort;
            1:       return kEastPort;
            2:       return kLocalPort;
            default: return kEastPort;
        endcase
    endfunction

    parameter direction_t goWest  = get_onehot_port(kWestPort);
    parameter direction_t goEast  = get_onehot_port(kEastPort);
    parameter direction_t goLocal = get_onehot_port(kLocalPort);

    //
    // Coordinate type — 1D ring position ID (0 to kRingSize-1)
    //
    // xWidth = $clog2(MAX_X) = GLOB_YX_WIDTH.
    // socmap_gen.py always sets MAX_X = 2^GLOB_YX_WIDTH (8 for 32-bit NOC,
    // 16 for 64-bit NOC), so this derivation is exact and requires no new macro.
    // Must match the VHDL CONST_localx port width (YX_WIDTH-1 downto 0).
    parameter int unsigned xWidth = $clog2(xMax);

    typedef struct packed {
        logic [xWidth-1:0] x;  // Hamiltonian ring position ID
    } xy_t;

    //
    // Flow control types
    //
    typedef enum logic {
        kFlowControlAckNack     = 1'b0,
        kFlowControlCreditBased = 1'b1
    } noc_flow_control_t;

    //
    // Packet info encoding
    //
    typedef logic [messageTypeWidth-1:0] message_t;

    typedef struct packed {
        logic head;
        logic tail;
    } preamble_t;

endpackage
