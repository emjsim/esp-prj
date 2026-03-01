module lookahead_router_wrapper #(
    parameter bit FlowControl = noc::kFlowControlAckNack,
    parameter int unsigned Width = 32,
    parameter bit [2:0] Ports = noc::AllPorts,
    parameter int unsigned DEST_SIZE = 1,
    parameter int unsigned QUEUE_SIZE = 4
) (
    input  logic clk,
    input  logic rst,
    // Coordinates (ring: only 1D position, no y)
    input  logic [noc::xWidth-1:0] CONST_localx,
    // Input ports (West, East, Local)
    input  logic [Width-1:0] data_w_in,
    input  logic [Width-1:0] data_e_in,
    input  logic [Width-1:0] data_p_in,
    input  logic [2:0] data_void_in,
    output logic [2:0] stop_out,
    // Output ports (West, East, Local)
    output logic [Width-1:0] data_w_out,
    output logic [Width-1:0] data_e_out,
    output logic [Width-1:0] data_p_out,
    output logic [2:0] data_void_out,
    input  logic [2:0] stop_in
);

    noc::xy_t position;
    assign position.x = CONST_localx;

    generate
        if (DEST_SIZE <= 1) begin
            lookahead_router #(
                .FlowControl(FlowControl),
                .DataWidth(Width - $bits(noc::preamble_t)),
                .Ports(Ports),
                .QUEUE_SIZE(QUEUE_SIZE)
            ) router_impl_i (
                .clk,
                .rst(~rst),
                .position,
                .data_w_in,
                .data_e_in,
                .data_p_in,
                .data_void_in,
                .stop_out,
                .data_w_out,
                .data_e_out,
                .data_p_out,
                .data_void_out,
                .stop_in
            );
        end else begin
            lookahead_router_multicast #(
                .FlowControl(FlowControl),
                .DataWidth(Width - $bits(noc::preamble_t)),
                .Ports(Ports),
                .DEST_SIZE(DEST_SIZE),
                .QUEUE_SIZE(QUEUE_SIZE)
            ) router_impl_i (
                .clk,
                .rst(~rst),
                .position,
                .data_w_in,
                .data_e_in,
                .data_p_in,
                .data_void_in,
                .stop_out,
                .data_w_out,
                .data_e_out,
                .data_p_out,
                .data_void_out,
                .stop_in
            );
        end
    endgenerate

endmodule
