// =============================================================================
// mem_buf  - circular re-read buffer (data not consumed on read)
// =============================================================================
module mem_buf #(
    parameter DW      = 512,
    parameter DEPTH   = 4
) (
    input  wire            clk,
    input  wire            rst_n,
    input  wire            i_clr,
    // write port
    input  wire            i_wr_en,
    input  wire [DW-1:0]   i_wr_dat,
    // read port
    input  wire            i_rd_start,
    input  wire            i_rd_ack,
    output wire [DW-1:0]   o_rd_dat,
    output wire            o_rd_vld,
    output wire            o_done,
    output wire            o_full
);

localparam integer ADDR_W = $clog2(DEPTH);

reg  [ADDR_W-1:0]  wptr;
reg  [ADDR_W-1:0]  raddr;
reg  [DW-1:0]      mem [0:DEPTH-1];
reg  [ADDR_W:0]    wr_cnt;
reg  [ADDR_W:0]    rd_len;
reg                rd_active;
reg                full_r;
integer i;

wire rd_com = i_rd_ack && (raddr == rd_len - 1'd1);

// Write path
// -----------------------------------------------------------------------------
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        wptr    <= {ADDR_W{1'b0}};
        wr_cnt  <= {(ADDR_W+1){1'b0}};
        full_r  <= 1'b0;
        for (i = 0; i < DEPTH; i = i + 1)
            mem[i] <= {DW{1'b0}};
    end else if (i_clr) begin
        wptr    <= {ADDR_W{1'b0}};
        wr_cnt  <= {(ADDR_W+1){1'b0}};
        full_r  <= 1'b0;
        for (i = 0; i < DEPTH; i = i + 1)
            mem[i] <= {DW{1'b0}};
    end else if (i_rd_start) begin
        wptr    <= {ADDR_W{1'b0}};
        wr_cnt  <= {(ADDR_W+1){1'b0}};
        full_r  <= 1'b0;
    end else begin
        if (i_wr_en) begin
            mem[wptr] <= i_wr_dat;
            wptr    <= wptr + 1'b1;
            wr_cnt  <= wr_cnt + 1'b1;
            full_r  <= (wr_cnt == DEPTH - 1);
        end
    end
end

// Read path
// -----------------------------------------------------------------------------
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        raddr    <= {ADDR_W{1'b0}};
    end else if (i_clr) begin
        raddr    <= {ADDR_W{1'b0}};
    end else if (i_rd_start) begin
        raddr    <= {ADDR_W{1'b0}};
    end else if (i_rd_ack) begin
        raddr <= raddr + 1'd1;
    end else begin
        raddr <= raddr;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        rd_len   <= {(ADDR_W+1){1'b0}};
    end else if (i_clr) begin
        rd_len   <= {(ADDR_W+1){1'b0}};
    end else if (i_rd_start) begin
        rd_len   <= (wr_cnt != 0) ? wr_cnt : rd_len;
    end else begin
        rd_len <= rd_len;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        rd_active <= 1'b0;
    end else if (i_clr) begin
        rd_active <= 1'b0;
    end else if (i_rd_start) begin
        rd_active <= 1'b1;
    end else if (rd_com) begin
        rd_active <= 1'b0;
    end else begin
        rd_active <= rd_active;
    end
end

assign o_rd_vld = (i_rd_start || rd_active) && i_rd_ack;
assign o_rd_dat = rd_active ? mem[raddr] : {DW{1'b0}};
assign o_done   = rd_com;
assign o_full   = full_r;

endmodule
