module pipe_handshake_clr
#(
    parameter DATA_WIDTH = 8
)
(
    input                          clk,
    input                          rst_n,
    input                          clr,

    input                          vld_in,
    output                         rdy_out,

    input      [DATA_WIDTH-1 : 0]  data_in,

    input                          rdy_in,
    output reg                     vld_out,

    output reg [DATA_WIDTH-1 : 0]  data_out
);

// Sequential logic: data_out
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        data_out <= {DATA_WIDTH{1'b0}};
    else if (clr)
        data_out <= {DATA_WIDTH{1'b0}};
    else if (vld_in & rdy_out)
        data_out <= data_in;
 end

// vld & rdy
assign rdy_out = !vld_out | rdy_in;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        vld_out <= 1'b0;
    else if (clr)
        vld_out <= 1'd0;
    else if (vld_in & rdy_out)
        vld_out <= 1'b1;
    else if (vld_out & rdy_in)
        vld_out <= 1'b0;

 end

endmodule
