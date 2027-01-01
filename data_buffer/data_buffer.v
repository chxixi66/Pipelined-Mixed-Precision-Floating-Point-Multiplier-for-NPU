module data_buffer #(
    parameter P_DW_DATA  = 512,
    parameter P_DW_CMD   = 64,
    parameter P_DEPTH    = 4,
    // cmd_bus field layout
    parameter RSRC_LSB   = 15,       // r1_src  [17:15]  operand-2 source select (read src)
    parameter RSRC_W     = 3,
    parameter R0SRC_LSB  = 8,        // r0_src  [10:8]   operand-1 source select (X inject)
    parameter R0SRC_W    = 3,
    parameter RDES_LSB   = 22,       // res_des [22]     result store target (bit22, both layouts)
    parameter RDES_W     = 1
) (
    // clock & reset
    input  wire                  clk,
    input  wire                  rst_n,
    // command interface
    input  wire                  i_cmd_start,
    input  wire [P_DW_CMD-1:0]   i_cmd_bus,
    input  wire                  i_cfg_div_rsqrt,
    input  wire                  i_cfg_poly,
    // data interface
    input  wire [P_DW_DATA-1:0]  i_ff0_dat,
    input  wire                  i_ff0_dat_vld,
    input  wire [P_DW_DATA-1:0]  i_res_dat,
    input  wire                  i_res_dat_vld,
    // output
    output wire [P_DW_DATA-1:0]  o_bufx_dat,
    output wire                  o_bufx_dat_vld,
    output wire [P_DW_DATA-1:0]  o_bufz_dat,
    output wire                  o_bufz_dat_vld,
    // error report
    output wire                  o_buf_overflow
);

// Local parameters - command field encodings (per r_src table in the spec)
// -----------------------------------------------------------------------------
localparam [RSRC_W-1:0] RSRC_FF0  = 3'b000;   // FF0  =000 : X injection (r0_src)
localparam [RSRC_W-1:0] RSRC_BUFX = 3'b101;   // BUFX =101 : read source  BUF_X (r1_src)
localparam [RSRC_W-1:0] RSRC_BUFZ = 3'b110;    // BUFZ =110 : read source  BUF_Z (r1_src)
// 001 FF1 / 010 FF2 / 011 SC1 / 100 RES / 111 CFG_A : not used by this module

localparam [RDES_W-1:0] RDES_NONE = 1'b0;     // res_des=0 : result not stored to BUF_Z
localparam [RDES_W-1:0] RDES_BUFZ = 1'b1;    // res_des=1 : result stored to BUF_Z

// cmd_bus decode
// -----------------------------------------------------------------------------
wire [RSRC_W-1:0]   r_src;       // r1_src : read source  (BUFX / BUFZ)
wire [R0SRC_W-1:0]  r0_src;      // r0_src : operand-1 source (FF0 -> X inject)
wire [RDES_W-1:0]   r_des;       // res_des : result store target
assign r_src  = i_cmd_bus[RSRC_LSB  +: RSRC_W];
assign r0_src = i_cmd_bus[R0SRC_LSB +: R0SRC_W];
assign r_des  = i_cmd_bus[RDES_LSB  +: RDES_W];

// r1_src edge detection -> a NEW read request per iteration
reg [RSRC_W-1:0] r_src_d;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        r_src_d <= RSRC_FF0;        // FF0(000) is neither BUF_X nor BUF_Z
    end else begin
        r_src_d <= r_src;
    end
end

wire r_src_bufx_rise = (r_src == RSRC_BUFX) && (r_src_d != RSRC_BUFX);
wire r_src_bufz_rise = (r_src == RSRC_BUFZ) && (r_src_d != RSRC_BUFZ);

// FF0 write-window counter
// -----------------------------------------------------------------------------
// div/rsqrt : 0..P_DEPTH-1  (X writes P_DEPTH beats)
// poly      : 0..2*P_DEPTH-1 (X writes 2*P_DEPTH beats -> 8-deep combo)
// -----------------------------------------------------------------------------
reg [2:0] wcnt_ff0;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        wcnt_ff0 <= 3'd0;
    end else if (r0_src != RSRC_FF0) begin
        wcnt_ff0 <= 3'd0;           // leave FF0 -> reset window
    end else if (i_ff0_dat_vld) begin
        if (i_cfg_poly) begin
            if (wcnt_ff0 < (2 * P_DEPTH - 1)) wcnt_ff0 <= wcnt_ff0 + 1'b1;
        end else begin
            if (wcnt_ff0 < (P_DEPTH - 1))     wcnt_ff0 <= wcnt_ff0 + 1'b1;
        end
    end
end

wire buf_x_done, buf_z_done;
wire buf_x_full, buf_z_full;

wire buf_x_start = i_cmd_start && (r_src == RSRC_BUFX);

// Mode-change detector -> clear both FIFOs on any config change
// -----------------------------------------------------------------------------
reg poly_d;
reg div_rsqrt_d;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        poly_d       <= 1'b0;
        div_rsqrt_d  <= 1'b0;
    end else begin
        poly_d       <= i_cfg_poly;
        div_rsqrt_d  <= i_cfg_div_rsqrt;
    end
end

wire fifo_clr = (i_cfg_poly != poly_d) || (i_cfg_div_rsqrt != div_rsqrt_d) ||
                (i_cmd_start && (r0_src == RSRC_FF0));

// Poly mode: record vld pattern (with gaps) during write, replay as ack
// on read command, so output rhythm matches input rhythm automatically.
// -----------------------------------------------------------------------------
reg [15:0] vld_pat;      // shift register: recorded vld pattern
reg [4:0]  pat_len;      // total cycles recorded
reg [4:0]  pat_idx;      // current replay index
reg        pat_active;   // 1 = replaying

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        vld_pat    <= 16'd0;
        pat_len    <= 5'd0;
        pat_idx    <= 5'd0;
        pat_active <= 1'b0;
    end else if (!i_cfg_poly || fifo_clr) begin
        vld_pat    <= 16'd0;
        pat_len    <= 5'd0;
        pat_idx    <= 5'd0;
        pat_active <= 1'b0;
    end else if (r0_src == RSRC_FF0) begin
        // recording: shift in vld on every cycle of write window
        vld_pat <= {vld_pat[14:0], i_ff0_dat_vld};
        pat_len <= pat_len + 1'b1;
    end else if (buf_x_start) begin
        // start replay on read command, align with recorded pattern
        pat_idx    <= pat_len - 1'b1;
        pat_active <= 1'b1;
    end else if (pat_active) begin
        if (pat_idx < pat_len)
            pat_idx <= pat_idx - 1'b1;
        else
            pat_active <= 1'b0;
    end
end

wire poly_rd_ack = pat_active ? vld_pat[pat_idx[3:0]] : 1'b0;

// Chaining for poly: Z starts immediately when X done fires.
wire buf_z_start = (i_cmd_start && (r_src == RSRC_BUFZ)) |
                   (i_cfg_poly && buf_x_done);

// Write request qualification
// -----------------------------------------------------------------------------
wire bufx_wr_req = (r0_src == RSRC_FF0) && i_ff0_dat_vld &&
                   (wcnt_ff0 < P_DEPTH);
wire bufz_wr_req = i_cfg_poly ? ((r0_src == RSRC_FF0) && i_ff0_dat_vld &&
                                 (wcnt_ff0 >= P_DEPTH)) :
                                ((r_des == RDES_BUFZ) && i_res_dat_vld);

// Overflow aggregation: pulse when a write hits an already-full buffer
reg overflow_r;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        overflow_r <= 1'b0;
    else
        overflow_r <= (bufx_wr_req && buf_x_full) |
                      (bufz_wr_req && buf_z_full);
end
assign o_buf_overflow = overflow_r;

// BUF_X / BUF_Z - two identical parameterized circular FIFOs
// -----------------------------------------------------------------------------
wire o_bufx_dat_vld_raw, o_bufz_dat_vld_raw;

mem_buf #(
    .DW    (P_DW_DATA),
    .DEPTH (P_DEPTH)
) u_buf_x (
    .clk        (clk),
    .rst_n      (rst_n),
    .i_clr      (fifo_clr),
    .i_wr_en    (bufx_wr_req && !buf_x_full),
    .i_wr_dat   (i_ff0_dat),
    .i_rd_start (buf_x_start),
    .i_rd_ack   (i_cfg_poly ? poly_rd_ack : i_res_dat_vld),
    .o_rd_dat   (o_bufx_dat),
    .o_rd_vld   (o_bufx_dat_vld_raw),
    .o_done     (buf_x_done),
    .o_full     (buf_x_full)
);

mem_buf #(
    .DW    (P_DW_DATA),
    .DEPTH (P_DEPTH)
) u_buf_z (
    .clk        (clk),
    .rst_n      (rst_n),
    .i_clr      (fifo_clr),
    .i_wr_en    (bufz_wr_req && !buf_z_full),
    .i_wr_dat   (i_cfg_poly ? i_ff0_dat : i_res_dat),
    .i_rd_start (buf_z_start),
    .i_rd_ack   (i_cfg_poly ? poly_rd_ack : i_res_dat_vld),
    .o_rd_dat   (o_bufz_dat),
    .o_rd_vld   (o_bufz_dat_vld_raw),
    .o_done     (buf_z_done),
    .o_full     (buf_z_full)
);

assign o_bufx_dat_vld = o_bufx_dat_vld_raw;
assign o_bufz_dat_vld = i_cfg_poly ? (o_bufz_dat_vld_raw && !o_bufx_dat_vld_raw) : o_bufz_dat_vld_raw;

endmodule
