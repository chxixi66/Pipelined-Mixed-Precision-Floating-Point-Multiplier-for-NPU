//######################################################################
// Company   : Nano-corechip
// Department: AI Department
// Copyright : (copyright c 2025) Nano-corechip. All rights reserved.
// Module    : fmul
// Function  : Multi-precision SIMD floating-point multiplier
//
//   FP16*FP16=FP16 | FP16*FP16=FP32 | FP16*FP32=FP32
//   BF16*BF16=BF16 | BF16*BF16=FP32 | BF16*FP32=FP32
//   FP32*FP32=FP32 | FP16*BF16=BF16 | FP16*BF16=FP32
//
// [Architecture] 3-stage pipeline :
//   Cycle0: Special_Test / Sign_Calculate / E_SUM / LZA
//   Cycle1: 3x12 multiplier bank (Karatsuba for FP32, direct for FP16/BF16) /
//           NORMALIZE / E_CORRECTION / ROUND
//   Cycle2: OVERFLOW/ZERO DETECTION / RESULT CORRECTION / PACKING
//######################################################################

module fmul (
//----- clock & reset -----
    input                       clk,
    input                       rst_n,          // async active-low reset

//----- control -----
    input                       i_op_en,        // input valid
    input                       i_op_satu,      // saturation: 0=overflow->Inf, 1=overflow->max normal
    input  [2:0]                i_op_rm,        // rounding mode (3'd5=RNE)
    input                       i_op_dis0,      // flush-to-zero/denorm

//----- precision config -----
    input                       i_opa_fp16,     // opa is fp16
    input                       i_opb_fp16,     // opb is fp16
    input                       i_res_fp16,     // result is fp16
    input                       i_res_bf16,     // result is bf16
    input                       i_res_fp32,     // result is fp32

//----- operands: lane0 (wide, 23-bit mantissa) -----
    input                       i_opa_s0, i_opa_s1,
    input  [7:0]                i_opa_e0, i_opa_e1,
    input  [22:0]               i_opa_m0,
    input  [9:0]                i_opa_m1,

//----- operands: lane1 (narrow, 10-bit mantissa) -----
    input                       i_opb_s0, i_opb_s1,
    input  [7:0]                i_opb_e0, i_opb_e1,
    input  [22:0]               i_opb_m0,
    input  [9:0]                i_opb_m1,

//----- exception flags -----
    output                      o_nan_in,       // input has NaN
    output                      o_inf_io,       // input or output has Inf
    output                      o_res_st,       // saturation occurred
    output                      o_res_vld,      // output valid

//----- result -----
    output [31:0]               o_res
);

//######################################################################
// internal signal renaming
//######################################################################
wire                        op_en    = i_op_en;
wire                        op_satu  = i_op_satu;
wire [2:0]                  op_rm    = i_op_rm;
wire                        op_dis0  = i_op_dis0;
wire                        opa_fp16 = i_opa_fp16;
wire                        opb_fp16 = i_opb_fp16;
wire                        res_fp16 = i_res_fp16;
wire                        res_bf16 = i_res_bf16;
wire                        res_fp32 = i_res_fp32;
wire                        opa_s0 = i_opa_s0, opa_s1 = i_opa_s1;
wire                        opb_s0 = i_opb_s0, opb_s1 = i_opb_s1;
wire [7:0]                  opa_e0 = i_opa_e0, opa_e1 = i_opa_e1;
wire [7:0]                  opb_e0 = i_opb_e0, opb_e1 = i_opb_e1;
wire [22:0]                 opa_m0 = i_opa_m0, opb_m0 = i_opb_m0;
wire [9:0]                  opa_m1 = i_opa_m1, opb_m1 = i_opb_m1;

wire                        nan_in, inf_io, res_st, res_vld;
wire [31:0]                 res_o;

assign o_nan_in = nan_in;
assign o_inf_io = inf_io;
assign o_res_st = res_st;
assign o_res_vld = res_vld;
assign o_res    = res_o;

wire op_en_r1, op_en_r2;

//######################################################################
// CYCLE 0 : input decode & preprocessing
//######################################################################

//--------- Special_Test: opa ---------
wire opa_e0_all1 = opa_fp16 ? (&opa_e0[4:0]) : (&opa_e0);
wire opa_e1_all1 = opa_fp16 ? (&opa_e1[4:0]) : (&opa_e1);
wire opa_e0_nt0  = (!opa_e0),  opa_e1_nt0 = (!opa_e1);
wire opa_e0_iso  = (!opa_e0_nt0), opa_e1_iso = (!opa_e1_nt0);
wire opa_m0_nt0  = (!opa_m0),  opa_m1_nt0 = (!opa_m1);
wire opa_m0_iso  = (!opa_m0_nt0), opa_m1_iso = (!opa_m1_nt0);
wire opa_nan0 = opa_e0_all1 && opa_m0_nt0;
wire opa_nan1 = opa_e1_all1 && opa_m1_nt0;
wire opa_inf0 = opa_e0_all1 && opa_m0_iso;
wire opa_inf1 = opa_e1_all1 && opa_m1_iso;
wire opa_z0   = opa_e0_iso  && opa_m0_iso;
wire opa_z1   = opa_e1_iso  && opa_m1_iso;

//--------- Special_Test: opb ---------
wire opb_e0_all1 = opb_fp16 ? (&opb_e0[4:0]) : (&opb_e0);
wire opb_e1_all1 = opb_fp16 ? (&opb_e1[4:0]) : (&opb_e1);
wire opb_e0_nt0  = (!opb_e0),  opb_e1_nt0 = (!opb_e1);
wire opb_e0_iso  = (!opb_e0_nt0), opb_e1_iso = (!opb_e1_nt0);
wire opb_m0_nt0  = (!opb_m0),  opb_m1_nt0 = (!opb_m1);
wire opb_m0_iso  = (!opb_m0_nt0), opb_m1_iso = (!opb_m1_nt0);
wire opb_nan0 = opb_e0_all1 && opb_m0_nt0;
wire opb_nan1 = opb_e1_all1 && opb_m1_nt0;
wire opb_inf0 = opb_e0_all1 && opb_m0_iso;
wire opb_inf1 = opb_e1_all1 && opb_m1_iso;
wire opb_z0   = opb_e0_iso  && opb_m0_iso;
wire opb_z1   = opb_e1_iso  && opb_m1_iso;

//--------- result special value merge ---------
wire res_inf0 = opa_inf0 | opb_inf0;
wire res_inf1 = opa_inf1 | opb_inf1;
wire res0_z_l = (opa_inf0 & opb_z0) | (opa_z0 & opb_inf0);
wire res1_z_l = (opa_inf1 & opb_z1) | (opa_z1 & opb_inf1);
wire res0_nan0 = opa_nan0 | opb_nan0 | res0_z_l;
wire res1_nan0 = opa_nan1 | opb_nan1 | res1_z_l;

wire res_nan0 = res0_nan0;
wire res_nan1 = res1_nan0;
wire res_z0   = opa_z0 | opb_z0;
wire res_z1   = opa_z1 | opb_z1;

wire [4:0] spc_p0_din = {res_nan1, res_nan0, res_inf1, res_inf0, op_satu};

//--------- Sign Calculate ---------
wire res0_s = opa_s0 ^ opb_s0;
wire res1_s = opa_s1 ^ opb_s1;

//--------- E_SUM: exponent extend & sum ---------
wire res_e8 = res_bf16 | res_fp32;
wire opa_edf = opa_fp16 & res_e8;
wire opb_edf = opb_fp16 & res_e8;
wire mix_f16 = opa_edf | opb_edf;

wire [7:0] opa_e0_u = opa_edf ? ((~(|opa_e0[4:0])) ? 8'd113 :
        {opa_e0[4],{3{~opa_e0[4]}},opa_e0[3:0]}) : opa_e0;
wire [7:0] opa_e1_u = opa_edf ? ((~(|opa_e1[4:0])) ? 8'd113 :
        {opa_e1[4],{3{~opa_e1[4]}},opa_e1[3:0]}) : opa_e1;
wire [7:0] opb_e0_u = opb_edf ? ((~(|opb_e0[4:0])) ? 8'd113 :
        {opb_e0[4],{3{~opb_e0[4]}},opb_e0[3:0]}) : opb_e0;
wire [7:0] opb_e1_u = opb_edf ? ((~(|opb_e1[4:0])) ? 8'd113 :
        {opb_e1[4],{3{~opb_e1[4]}},opb_e1[3:0]}) : opb_e1;

wire dn_f32_0 = (opa_e0_iso && !opa_edf) || (opb_e0_iso && !opb_edf);
wire dn_f32_1 = (opa_e1_iso && !opa_edf) || (opb_e1_iso && !opb_edf);

wire [8:0] exp0_sum = opa_e0_u + opb_e0_u;
wire [8:0] exp1_sum = opa_e1_u + opb_e1_u;

//--------- mantissa preprocessing: add hidden bit ---------
wire [23:0] opa_man0 = {~opa_e0_iso, opa_m0};
wire [23:0] opb_man0 = {~opb_e0_iso, opb_m0};
wire [10:0] opa_man1 = {~opa_e1_iso, opa_m1};
wire [10:0] opb_man1 = {~opb_e1_iso, opb_m1};

//====== 24-bit split & Karatsuba sum & FP16/BF16 mantissa sum ======
wire [11:0] opa0_hi = opa_man0[23:12], opa0_lo = opa_man0[11:0];
wire [11:0] opb0_hi = opb_man0[23:12], opb0_lo = opb_man0[11:0];

wire [12:0] sum_a = opa0_hi + opa0_lo;
wire [12:0] sum_b = opb0_hi + opb0_lo;

wire [10:0] fp16_mant_sum = {1'b0, opa_man0[22:13] & {10{~opa_e0_iso}}} +
                            {1'b0, opb_man0[22:13] & {10{~opa_e0_iso}}};

wire [7:0]  bf16_mant_sum = {1'b0, opa_man0[22:16] & {7{~opa_e0_iso}}} +
                            {1'b0, opb_man0[22:16] & {7{~opa_e0_iso}}};

//--------- LZA: input leading-zero prediction ---------
wire clz0_en_a0 = opa_e0_iso && opa_m0_nt0;
wire clz1_en_b0 = opb_e0_iso && opb_m0_nt0;
wire clz0_en_a1 = opa_e1_iso && opa_m1_nt0;
wire clz1_en_b1 = opb_e1_iso && opb_m1_nt0;

wire [4:0] clz_a0, clz_b0;
wire       clz_a0_allz, clz_b0_allz;
clz_w8_n #(3) u0_clz_a (
    .i_op_en(clz0_en_a0), .i_data(opa_man0),
    .o_clz_num(clz_a0), .o_allz(clz_a0_allz)
);
clz_w8_n #(3) u0_clz_b (
    .i_op_en(clz1_en_b0), .i_data(opb_man0),
    .o_clz_num(clz_b0), .o_allz(clz_b0_allz)
);
wire [5:0] pred_clz0 = clz_a0 + clz_b0;

wire [3:0] clz_a1, clz_b1;
wire       clz_a1_allz, clz_b1_allz;
clz_w8_n #(2) u1_clz_a (
    .i_op_en(clz0_en_a1), .i_data({opa_man1, 5'd0}),
    .o_clz_num(clz_a1), .o_allz(clz_a1_allz)
);
clz_w8_n #(2) u1_clz_b (
    .i_op_en(clz1_en_b1), .i_data({opb_man1, 5'd0}),
    .o_clz_num(clz_b1), .o_allz(clz_b1_allz)
);
wire [4:0] pred_clz1 = clz_a1 + clz_b1;

wire use_f16_mul0 = res_fp16 | (mix_f16 & res_bf16);

wire [11:0] mul0_a = res_fp32 ? opa0_lo : use_f16_mul0 ?
                     {2'd0, opa_man0[22:13]} : {5'd0, opa_man0[22:16]};
wire [11:0] mul0_b = res_fp32 ? opb0_lo : use_f16_mul0 ?
                     {2'd0, opb_man0[22:13]} : {5'd0, opb_man0[22:16]};

wire [11:0] mul1_a = res_fp32 ? opa0_hi : {1'd0, opa_man1};
wire [11:0] mul1_b = res_fp32 ? opb0_hi : {1'd0, opb_man1};

wire [11:0] mul2_a = res_fp32 ? sum_a[11:0] : 12'd0;
wire [11:0] mul2_b = res_fp32 ? sum_b[11:0] : 12'd0;

//######################################################################
// CYCLE 0 -> CYCLE 1 : pipeline registers (stage 1)
//######################################################################
localparam P02_WD = 9*2 + 1*2;

wire [8:0] exp0_sum_r1, exp1_sum_r1;
wire       res_z0_p_r1, res_z1_p_r1;
pipe_r1 #(P02_WD) u0_esum_p1 (
    .clk(clk), .rst_n(rst_n), .en(op_en),
    .din({exp1_sum, exp0_sum, res_z1, res_z0}),
    .dout({exp1_sum_r1, exp0_sum_r1, res_z1_p_r1, res_z0_p_r1})
);

localparam P03_WD = 5 + 3 + 1;

wire       res_fp32_r1, res_bf16_r1, res_fp16_r1;
wire       res0_s_r1, res1_s_r1;
wire [2:0] op_rm_r1;
wire mix_f16_r1;
pipe_r1 #(P03_WD) u0_p03_p1 (
    .clk(clk), .rst_n(rst_n), .en(op_en),
    .din({op_rm, res_fp32, res_bf16, res_fp16, res1_s, res0_s, mix_f16}),
    .dout({op_rm_r1, res_fp32_r1, res_bf16_r1, res_fp16_r1, res1_s_r1, res0_s_r1, mix_f16_r1})
);

wire [4:0] spc_p3_dout_r1;
pipe_r1 #(5) u0_spc_pipe1 (
    .clk(clk), .rst_n(rst_n), .en(op_en),
    .din(spc_p0_din), .dout(spc_p3_dout_r1)
);

wire [5:0] pred_clz0_r1;
wire [4:0] pred_clz1_r1;

pipe_r1 #(11) u0_pred_clz_p1 (
    .clk(clk), .rst_n(rst_n), .en(op_en),
    .din({pred_clz1, pred_clz0}),
    .dout({pred_clz1_r1, pred_clz0_r1})
);

wire op_dis0_r1;
pipe_r1 #(1) u_dis0_p1 (.clk(clk), .rst_n(rst_n), .en(op_en),
    .din(op_dis0), .dout(op_dis0_r1));

//===== Karatsuba sum & mantissa sum stage 1 =====
wire [12:0] sum_a_r1, sum_b_r1;
wire [10:0] fp16_mant_sum_r1;
wire [7:0]  bf16_mant_sum_r1;
pipe_r1 #(13) u_sum_a_p1 (.clk(clk),.rst_n(rst_n),.en(op_en),.din(sum_a),.dout(sum_a_r1));

pipe_r1 #(13) u_sum_b_p1 (.clk(clk),.rst_n(rst_n),.en(op_en),.din(sum_b),.dout(sum_b_r1));

pipe_r1 #(19) u_mantsum_p1 (.clk(clk),.rst_n(rst_n),.en(op_en),
    .din({bf16_mant_sum, fp16_mant_sum}), .dout({bf16_mant_sum_r1, fp16_mant_sum_r1}));

wire dn_f32_0_r1, dn_f32_1_r1;
pipe_r1 #(2) u0_dnf32_p1 (
    .clk(clk), .rst_n(rst_n), .en(op_en),
    .din({dn_f32_1, dn_f32_0}), .dout({dn_f32_1_r1, dn_f32_0_r1})
);

wire [23:0] mul0_r1, mul1_r1, mul2_r1;
imul_f12 u_mul0 (.clk(clk),.rst_n(rst_n),.i_op_en(op_en),
    .i_opa(mul0_a),.i_opb(mul0_b),.o_res(mul0_r1));

imul_f12 u_mul1 (.clk(clk),.rst_n(rst_n),.i_op_en(op_en),
    .i_opa(mul1_a),.i_opb(mul1_b),.o_res(mul1_r1));

imul_f12 u_mul2 (.clk(clk),.rst_n(rst_n),.i_op_en(op_en),
    .i_opa(mul2_a),.i_opb(mul2_b),.o_res(mul2_r1));

pipe_en_r1 #(1) u0_en_p1 (.clk(clk), .rst_n(rst_n), .din(op_en), .dout(op_en_r1));

//######################################################################
// CYCLE 1 : 3x12 multiplier bank + product reconstruction + round
//######################################################################

//==== FP32 Karatsuba product reconstruction ====
// z0 = lo*lo (mul0), z2 = hi*hi (mul1), z1 = (hi+lo)*(hi+lo) - z0 - z2

wire [25:0] sum_prod_r1 = {2'b0, mul2_r1}
    + (sum_a_r1[12] ? {1'b0, sum_b_r1[12], sum_b_r1[11:0], 12'd0} : 26'd0)
    + (sum_b_r1[12] ? {2'd0, sum_a_r1[11:0], 12'd0} : 26'd0);

wire [25:0] z1_r1 = sum_prod_r1 - {2'b0, mul0_r1} - {2'b0, mul1_r1};
wire [47:0] man0_mul_fp32_r1 = ({24'd0, mul0_r1} + ({22'd0, z1_r1} << 12) + {mul1_r1, 24'd0});

//==== FP16/BF16 product reconstruction ====
wire [10:0] fp16_mid_r1 = fp16_mant_sum_r1[9:0] + mul0_r1[19:10];

wire fp16_s46_r1 = (pred_clz0_r1) ? fp16_mid_r1[10] : ~(fp16_mant_sum_r1[10] ^ fp16_mid_r1[10]);
wire fp16_c47_r1 = (pred_clz0_r1) ? 1'b0 : (fp16_mant_sum_r1[10] | fp16_mid_r1[10]);
wire [47:0] man0_mul_fp16_r1 = {fp16_c47_r1, fp16_s46_r1, fp16_mid_r1[9:0], mul0_r1[9:0], 26'd0};

wire [7:0] bf16_mid_r1 = bf16_mant_sum_r1[6:0] + mul0_r1[13:7];

wire bf16_s46_r1 = (pred_clz0_r1) ? bf16_mid_r1[7] : ~(bf16_mant_sum_r1[7] ^ bf16_mid_r1[7]);
wire bf16_c47_r1 = (pred_clz0_r1) ? 1'b0 : (bf16_mant_sum_r1[7] | bf16_mid_r1[7]);
wire [47:0] man0_mul_bf16_r1 = {bf16_c47_r1, bf16_s46_r1, bf16_mid_r1[6:0], mul0_r1[6:0], 32'd0};

wire use_f16_recon_r1 = res_fp16_r1 | (mix_f16_r1 & res_bf16_r1);
wire [47:0] man0_mul_r1 = res_fp32_r1 ? man0_mul_fp32_r1 : use_f16_recon_r1 ? man0_mul_fp16_r1 : man0_mul_bf16_r1;
wire [23:0] man1_mul_p_r1 = mul1_r1;
wire [21:0] man1_mul_r1 = man1_mul_p_r1[21:0];

//----- product parse -----
wire m0_mul_ov_r1 = man0_mul_r1[47];
wire m1_mul_ov_r1 = man1_mul_r1[21];

wire [5:0] m0_mul_zm1_r1 = pred_clz0_r1 - 6'd1;
wire [5:0] m0_mul_znum_r1 = ((!m0_mul_ov_r1) && man0_mul_r1[47 - pred_clz0_r1]) ? m0_mul_zm1_r1 : pred_clz0_r1;

wire [4:0] m1_mul_zm1_r1 = pred_clz1_r1 - 5'd1;
wire [4:0] m1_mul_znum_r1 = ((!m1_mul_ov_r1) && man1_mul_r1[21 - pred_clz1_r1]) ? m1_mul_zm1_r1 : pred_clz1_r1;

wire m0_clz_en_r1 = (!m0_mul_ov_r1) && (|pred_clz0_r1);
wire m1_clz_en_r1 = (!m1_mul_ov_r1) && (|pred_clz1_r1);

//----- underflow boundary -----
wire man0_lin1_p_r1 = (&man0_mul_r1[46:39]) &&
                      (res_bf16_r1 | (&man0_mul_r1[38:36])) &&
                      ((!res_fp32_r1) | (&man0_mul_r1[35:23]));
wire exp0_lin1_p_r1 = res_fp16_r1 ? (exp0_sum_r1 == 9'd15) :
                                    (exp0_sum_r1 == 9'd127);

wire man1_lin1_p_r1 = (&man1_mul_p_r1[20:13]) &&
                      (res_bf16_r1 | (&man1_mul_p_r1[13:10]));
wire exp1_lin1_p_r1 = res_fp16_r1 ? (exp1_sum_r1 == 9'd15) :
                                    (exp1_sum_r1 == 9'd127);

wire man0_lin1_r1 = man0_lin1_p_r1 && exp0_lin1_p_r1;
wire man1_lin1_r1 = man1_lin1_p_r1 && exp1_lin1_p_r1;

//----- NORMALIZE -----
wire [45:0] m0_mul_rsft_r1 = man0_mul_r1[45:0] << m0_mul_znum_r1[4:0];
wire [19:0] m1_mul_rsft_r1 = man1_mul_r1[19:0] << m1_mul_znum_r1[3:0];

wire [46:0] m0_mul_merg_r1 = m0_mul_ov_r1 ? man0_mul_r1[46:0] : {m0_mul_rsft_r1, 1'b0};
wire [20:0] m1_mul_merg_r1 = m1_mul_ov_r1 ? man1_mul_r1[20:0] : {m1_mul_rsft_r1, 1'b0};

wire [22:0] man0_pre_r1 = m0_mul_merg_r1[46:24];
wire [9:0]  man1_pre_r1 = m1_mul_merg_r1[20:11];

//----- rounding input prep: GRS (guard/round/sticky) -----
// left-align the mantissa for each output format into a fixed-width bus with
// zero padding, then take G/R at the top and OR all discarded bits as sticky

wire [44:0] man0_rd_in_r1 = res_bf16_r1 ? {m0_mul_merg_r1[40:0], 4'd0} :
                            res_fp16_r1 ? {m0_mul_merg_r1[37:0], 7'd0} :
                                          {m0_mul_merg_r1[24:0], 20'd0};
wire [18:0] man1_rd_in_r1 = res_bf16_r1 ? {m1_mul_merg_r1[14:0], 4'd0} :
                                          {m1_mul_merg_r1[11:0], 7'd0};

wire [2:0] man0_grs_r1 = {man0_rd_in_r1[44], man0_rd_in_r1[43], |man0_rd_in_r1[42:0]};
wire [2:0] man1_grs_r1 = {man1_rd_in_r1[18], man1_rd_in_r1[17], |man1_rd_in_r1[16:0]};

//----- E_CORRECTION -----
wire [9:0] res0_eadded_clz_r1 = (res_fp16_r1 ? -10'd14 :
                                 dn_f32_0_r1 ? -10'd126 : -10'd127) - {4'd0, m0_mul_znum_r1};
wire [9:0] res1_eadded_clz_r1 = (res_fp16_r1 ? -10'd14 :
                                 dn_f32_1_r1 ? -10'd126 : -10'd127) - {5'd0, m1_mul_znum_r1};

wire [9:0] res0_eadded_r1 = m0_clz_en_r1 ? res0_eadded_clz_r1 :
    res_fp16_r1 ?
        {{3{1'd1}},{3{1'd1}},2'd0,m0_mul_ov_r1,~m0_mul_ov_r1} :
        {{3{1'd1}},{3{1'd0}},2'd0,m0_mul_ov_r1,~m0_mul_ov_r1};
wire [9:0] res1_eadded_r1 = m1_clz_en_r1 ? res1_eadded_clz_r1 :
    res_fp16_r1 ?
        {{3{1'd1}},{3{1'd1}},2'd0,m1_mul_ov_r1,~m1_mul_ov_r1} :
        {{3{1'd1}},{3{1'd0}},2'd0,m1_mul_ov_r1,~m1_mul_ov_r1};

//----- PRE_RESULT -----
wire man0_rd_r1, man1_rd_r1;
round_mode #(3) u0_man0_rd (
    .i_op_en(op_en_r1), .i_op_sign(res0_s_r1),
    .i_rd_mode(op_rm_r1), .i_data(man0_grs_r1), .o_res_rd(man0_rd_r1)
);
round_mode #(3) u1_man1_rd (
    .i_op_en(op_en_r1), .i_op_sign(res1_s_r1),
    .i_rd_mode(op_rm_r1), .i_data(man1_grs_r1), .o_res_rd(man1_rd_r1)
);

wire [32:0] res0_add_r1 = {1'd0, exp0_sum_r1, man0_pre_r1};
wire [19:0] res1_add_r1 = {1'd0, exp1_sum_r1, man1_pre_r1};

wire b16_rd0_r1 = man0_rd_r1 && res_bf16_r1;
wire b16_rd1_r1 = man1_rd_r1 && res_bf16_r1;
wire f16_rd0_r1 = man0_rd_r1 && res_fp16_r1;
wire f16_rd1_r1 = man1_rd_r1 && res_fp16_r1;
wire f32_rd0_r1 = man0_rd_r1 && res_fp32_r1;

wire [22:0] res0_madded_r1 = {2'd0, 1'd0, 3'd0, b16_rd0_r1, 2'd0, f16_rd0_r1, 12'd0, f32_rd0_r1};
wire [9:0]  res1_madded_r1 = {2'd0, 1'd0, 3'd0, b16_rd1_r1, 2'd0, f16_rd1_r1};

wire [32:0] res0_added_r1 = {res0_eadded_r1, res0_madded_r1};
wire [19:0] res1_added_r1 = {res1_eadded_r1, res1_madded_r1};

wire [33:0] res0_pre_r1 = res0_add_r1 + res0_added_r1;
wire [20:0] res1_pre_r1 = res1_add_r1 + res1_added_r1;

wire res0_den_r1 = res0_pre_r1[32] || (!res0_pre_r1[32] && !(|res0_pre_r1[31:23]));
wire res1_den_r1 = res1_pre_r1[19] || (!res1_pre_r1[19] && !(|res1_pre_r1[18:10]));

//----- denormal output: gradual underflow right shift -----
// Underflow (exp biased < 0): normal mantissa 1.m must be right-shifted so that
// result = m*dn * 2^(-bias-1); shift = 1 - exp_biased. Exponent forced to 0.

wire [10:0] exp_unrd0_r1 = {1'b0, exp0_sum_r1[8:0]} + res0_eadded_r1[9:0];
wire [8:0]  dn_shift0_f_r1 = 9'd1 - exp_unrd0_r1[8:0];
wire [7:0]  dn_shift0_r1   = dn_shift0_f_r1[7:0];
wire [32:0] dn_sft0_r1     = {1'b1, man0_pre_r1, man0_grs_r1[1], man0_grs_r1[0], 7'd0} >> dn_shift0_r1;

// man0_pre bits that fall below position 0 after >>dn_shift0
// old[9]=man0_pre[0], falls off when dn_shift0>=10; fallen range = man0_pre[0 : dn_shift0-10]
wire [7:0]  fallen_n0_r1   = (dn_shift0_r1 >= 8'd10) ? (dn_shift0_r1 - 8'd9) : 8'd0;
wire [22:0] fallen_mask0_r1 = (fallen_n0_r1 >= 8'd23) ? 23'h7fffff : ((23'h1 << fallen_n0_r1) - 23'h1);
wire        fallen_s0_r1   = |(man0_pre_r1 & fallen_mask0_r1);

wire [9:0]  dn0_f16_man_r1 = dn_sft0_r1[31:22];
wire        dn0_f16_g_r1   = dn_sft0_r1[21];
wire        dn0_f16_r_r1   = dn_sft0_r1[20];
wire        dn0_f16_s_r1   = |dn_sft0_r1[19:0] | man0_grs_r1[0] | man0_grs_r1[1] | fallen_s0_r1;
wire        dn0_f16_up_r1  = dn0_f16_g_r1 & (dn0_f16_r_r1 | dn0_f16_s_r1 | dn0_f16_man_r1[0]);
wire [6:0]  dn0_bf16_man_r1 = dn_sft0_r1[31:25];
wire        dn0_bf16_g_r1   = dn_sft0_r1[24];
wire        dn0_bf16_r_r1   = dn_sft0_r1[23];
wire        dn0_bf16_s_r1   = |dn_sft0_r1[22:0] | man0_grs_r1[0] | man0_grs_r1[1] | fallen_s0_r1;
wire        dn0_bf16_up_r1  = dn0_bf16_g_r1 & (dn0_bf16_r_r1 | dn0_bf16_s_r1 | dn0_bf16_man_r1[0]);
wire [7:0]  dn0_bf16_manr_r1 = {1'b0, dn0_bf16_man_r1} + dn0_bf16_up_r1;

wire [22:0] dn0_f32_man_r1 = dn_sft0_r1[31:9];
wire        dn0_f32_g_r1   = dn_sft0_r1[8];
wire        dn0_f32_r_r1   = dn_sft0_r1[7];
wire        dn0_f32_s_r1   = |dn_sft0_r1[6:0] | man0_grs_r1[0] | man0_grs_r1[1] | fallen_s0_r1;
wire        dn0_f32_up_r1  = dn0_f32_g_r1 & (dn0_f32_r_r1 | dn0_f32_s_r1 | dn0_f32_man_r1[0]);
wire [10:0] dn0_f16_manr_r1 = {1'b0, dn0_f16_man_r1} + dn0_f16_up_r1;
wire        dn0_f16_of_r1   = dn0_f16_manr_r1[10];
wire [23:0] dn0_f32_manr_r1 = {1'b0, dn0_f32_man_r1} + dn0_f32_up_r1;

wire dn_zero0_r1 = res0_den_r1 && ~(|dn_sft0_r1[31:9]) && ~dn0_f32_up_r1 && ~dn0_f16_up_r1 && ~dn0_bf16_up_r1;

wire [8:0]  dn_shift1_f_r1 = 9'd1 - (exp1_sum_r1[8:0] + res1_eadded_r1[8:0]);
wire [7:0]  dn_shift1_r1   = dn_shift1_f_r1[7:0];
wire [18:0] dn_sft1_r1     = {1'b1, man1_pre_r1, man1_grs_r1[1], man1_grs_r1[0], 6'd0} >> dn_shift1_r1;

// man1_pre bits that fall below position 0 after >>dn_shift1
// old[8]=man1_pre[0], falls off when dn_shift1>=9; fallen range = man1_pre[0 : dn_shift1-9]
wire [7:0]  fallen_n1_r1   = (dn_shift1_r1 >= 8'd9) ? (dn_shift1_r1 - 8'd8) : 8'd0;
wire [9:0]  fallen_mask1_r1 = (fallen_n1_r1 >= 8'd10) ? 10'h3ff : ((10'h1 << fallen_n1_r1) - 10'h1);
wire        fallen_s1_r1   = |(man1_pre_r1 & fallen_mask1_r1);

wire [9:0]  dn1_f16_man_r1 = dn_sft1_r1[17:8];
wire        dn1_f16_g_r1   = dn_sft1_r1[7];
wire        dn1_f16_r_r1   = dn_sft1_r1[6];
wire        dn1_f16_s_r1   = |dn_sft1_r1[5:0] | man1_grs_r1[0] | man1_grs_r1[1] | fallen_s1_r1;
wire        dn1_f16_up_r1  = dn1_f16_g_r1 & (dn1_f16_r_r1 | dn1_f16_s_r1 | dn1_f16_man_r1[0]);

wire [6:0]  dn1_bf16_man_r1 = dn_sft1_r1[17:11];
wire        dn1_bf16_g_r1   = dn_sft1_r1[10];
wire        dn1_bf16_r_r1   = dn_sft1_r1[9];
wire        dn1_bf16_s_r1   = |dn_sft1_r1[8:0] | man1_grs_r1[0] | man1_grs_r1[1] | fallen_s1_r1;
wire        dn1_bf16_up_r1  = dn1_bf16_g_r1 & (dn1_bf16_r_r1 | dn1_bf16_s_r1 | dn1_bf16_man_r1[0]);
wire [10:0] dn1_f16_manr_r1 = {1'b0, dn1_f16_man_r1} + dn1_f16_up_r1;
wire        dn1_f16_of_r1   = dn1_f16_manr_r1[10];
wire [7:0]  dn1_bf16_manr_r1 = {1'b0, dn1_bf16_man_r1} + dn1_bf16_up_r1;

wire dn_zero1_r1 = res1_den_r1 && ~(|dn_sft1_r1[17:8]) && ~dn1_f16_up_r1 && ~dn1_bf16_up_r1;

wire res_z0_r1 = res_z0_p_r1 || dn_zero0_r1;
wire res_z1_r1 = res_z1_p_r1 || dn_zero1_r1;

//######################################################################
// CYCLE 1 -> CYCLE 2 : pipeline registers (stage 2)
//######################################################################
wire       res_z0_r2, res_z1_r2;
wire       dn0_f16_of_r2, dn1_f16_of_r2;
pipe_r1 #(4) u0_esum_p2 (
    .clk(clk), .rst_n(rst_n), .en(op_en_r1),
    .din({res_z1_r1, res_z0_r1, dn0_f16_of_r1, dn1_f16_of_r1}),
    .dout({res_z1_r2, res_z0_r2, dn0_f16_of_r2, dn1_f16_of_r2})
);

wire       res_fp32_r2, res_bf16_r2, res_fp16_r2;
wire       res0_s_r2, res1_s_r2;
pipe_r1 #(5) u0_p03_p2 (
    .clk(clk), .rst_n(rst_n), .en(op_en_r1),
    .din({res_fp32_r1, res_bf16_r1, res_fp16_r1, res1_s_r1, res0_s_r1}),
    .dout({res_fp32_r2, res_bf16_r2, res_fp16_r2, res1_s_r2, res0_s_r2})
);

wire [4:0] spc_p3_dout_r2;
wire res_nan1_r2, res_nan0_r2, res_inf1_r2, res_inf0_r2, op_satu_r2;
pipe_r1 #(5) u0_spc_pipe2 (
    .clk(clk), .rst_n(rst_n), .en(op_en_r1),
    .din(spc_p3_dout_r1), .dout(spc_p3_dout_r2)
);
assign {res_nan1_r2, res_nan0_r2, res_inf1_r2, res_inf0_r2, op_satu_r2} = spc_p3_dout_r2;

wire op_dis0_r2;
pipe_r1 #(1) u_dis0_p2 (.clk(clk), .rst_n(rst_n), .en(op_en_r1),
    .din(op_dis0_r1), .dout(op_dis0_r2));

wire man0_lin1_r2, man1_lin1_r2;
wire res0_den_r2, res1_den_r2;
wire [33:0] res0_pre_r2;
wire [20:0] res1_pre_r2;

pipe_r1 #(2 + 2 + 34 + 21) u0_man_p2 (
    .clk(clk), .rst_n(rst_n), .en(op_en_r1),
    .din({res0_den_r1, res1_den_r1, man0_lin1_r1, man1_lin1_r1, res0_pre_r1, res1_pre_r1}),
    .dout({res0_den_r2, res1_den_r2, man0_lin1_r2, man1_lin1_r2, res0_pre_r2, res1_pre_r2})
);

wire [10:0] dn0_f16_manr_r2, dn1_f16_manr_r2;
wire [7:0]  dn0_bf16_manr_r2, dn1_bf16_manr_r2;
wire [23:0] dn0_f32_manr_r2;

pipe_r1 #(22 + 16 + 24) u0_manr_p2 (
    .clk(clk), .rst_n(rst_n), .en(op_en_r1),
    .din({dn0_f16_manr_r1, dn1_f16_manr_r1, dn0_bf16_manr_r1, dn1_bf16_manr_r1, dn0_f32_manr_r1}),
    .dout({dn0_f16_manr_r2, dn1_f16_manr_r2, dn0_bf16_manr_r2, dn1_bf16_manr_r2, dn0_f32_manr_r2})
);

pipe_en_r1 #(1) u0_en_p2 (.clk(clk), .rst_n(rst_n), .din(op_en_r1), .dout(op_en_r2));

//######################################################################
// CYCLE 2 : overflow/zero detection + pack
//######################################################################

//----- overflow detection -----
wire res_ov_00_p_r2 = res_fp16_r2 ? res0_pre_r2[28] : res0_pre_r2[31];
wire res_ov_10_p_r2 = res_fp16_r2 ? res1_pre_r2[15] : res1_pre_r2[18];
wire res_ov_00_r2 = (!res0_pre_r2[32]) & res_ov_00_p_r2;
wire res_ov_10_r2 = (!res1_pre_r2[19]) & res_ov_10_p_r2;
wire res_ov_01_r2 = (!res0_pre_r2[32]) & (res_fp16_r2 ? (res0_pre_r2[27:23]) : (&res0_pre_r2[30:23]));
wire res_ov_11_r2 = (!res1_pre_r2[19]) & (res_fp16_r2 ? (res1_pre_r2[14:10]) : (&res1_pre_r2[17:10]));
wire res_ov0_r2 = res_inf0_r2 || res_ov_00_r2 || res_ov_01_r2;
wire res_ov1_r2 = res_inf1_r2 || res_ov_10_r2 || res_ov_11_r2;

//----- zero detection -----
wire res_zr_0_r2 = res_fp16_r2 ? ((!(|res0_pre_r2[27:23])) && (!(|res0_pre_r2[22:0]))) :
                                 ((!(|res0_pre_r2[30:23])) && (!(|res0_pre_r2[22:0])));
wire res_zr_1_r2 = res_fp16_r2 ? ((!(|res1_pre_r2[14:10])) && (!(|res1_pre_r2[9:0]))) :
                                 ((!(|res1_pre_r2[17:10])) && (!(|res1_pre_r2[9:0])));

wire res_zr1_0_r2 = res_zr_0_r2 && man0_lin1_r2 && (!res_z0_r2);
wire res_zr1_1_r2 = res_zr_1_r2 && man1_lin1_r2 && (!res_z1_r2);
wire res_zr0_p_r2 = res_zr_0_r2 && (!res_ov_00_r2) && (!res0_den_r2);
wire res_zr1_p_r2 = res_zr_1_r2 && (!res_ov_10_r2) && (!res1_den_r2);
wire res_zr0_r2 = res_z0_r2 || res_zr0_p_r2;
wire res_zr1_r2 = res_z1_r2 || res_zr1_p_r2;

//----- RESULT CORRECTION: result MUX -----
wire res0_p_znan_r2 = res_nan0_r2 || res_zr0_r2;
wire res1_p_znan_r2 = res_nan1_r2 || res_zr1_r2;

wire [30:0] res0_p_dn_r2 = res_fp16_r2 ?
    (dn0_f16_of_r2 ? {3'd0, 5'd1, 10'd0, 13'd0} :
                     {3'd0, 5'd0, dn0_f16_manr_r2[9:0], 13'd0}) :
    res_bf16_r2 ? {7'd0, dn0_bf16_manr_r2[7], dn0_bf16_manr_r2[6:0], 16'd0} :
                  (dn0_f32_manr_r2[23] ? {8'd1, 23'd0} :
                                         {8'd0, dn0_f32_manr_r2[22:0]});

wire dn0_up_to_norm_r2 = res_fp16_r2 ? dn0_f16_of_r2 :
                         res_bf16_r2 ? dn0_bf16_manr_r2[7] :
                                       dn0_f32_manr_r2[23];

wire [17:0] res1_p_dn_r2 = res_fp16_r2 ?
    (dn1_f16_of_r2 ? {3'd0, 5'd1, 10'd0} :
                     {3'd0, 5'd0, dn1_f16_manr_r2[9:0]}) :
    {7'd0, dn1_bf16_manr_r2[7], dn1_bf16_manr_r2[6:0], 3'd0};

wire [30:0] res0_p_r2 = res0_p_znan_r2 ? {{7{res_nan0_r2}}, res_nan0_r2 | res_zr1_0_r2, {23{res_nan0_r2}}} :
                         res_ov0_r2     ? {{7{1'd1}}, !op_satu_r2, {23{op_satu_r2}}} :
                         res0_den_r2    ? ((op_dis0_r2 & ~dn0_up_to_norm_r2) ? 31'd0 : res0_p_dn_r2) :
                                          res0_pre_r2[30:0];

wire dn1_up_to_norm_r2 = res_fp16_r2 ? dn1_f16_of_r2 : dn1_bf16_manr_r2[7];

wire [17:0] res1_p_r2 = res1_p_znan_r2 ? {{7{res_nan1_r2}}, res_nan1_r2 | res_zr1_1_r2, {10{res_nan1_r2}}} :
                         res_ov1_r2     ? {{7{1'd1}}, !op_satu_r2, {10{op_satu_r2}}} :
                         res1_den_r2    ? ((op_dis0_r2 & ~dn1_up_to_norm_r2) ? 18'd0 : res1_p_dn_r2) :
                                          res1_pre_r2[17:0];

wire res0_s_out_r2 = res_nan0_r2 ? 1'b0 : res0_s_r2;
wire res1_s_out_r2 = res_nan1_r2 ? 1'b0 : res1_s_r2;

//----- RESULT_PACKING -----
assign res_o = res_fp32_r2 ? {res0_s_out_r2, res0_p_r2} :
              res_fp16_r2 ? ({res1_s_out_r2, res1_p_r2[14:0], res0_s_out_r2, res0_p_r2[27:13]}) :
                            ({res1_s_out_r2, res1_p_r2[17:3], res0_s_out_r2, res0_p_r2[30:16]});

//######################################################################
// output exception flags
//######################################################################
assign nan_in = ((res_nan1_r2 && (!res_fp32_r2)) || res_nan0_r2) & op_en_r2;

wire inf_ovf_p0_r2 = (res_ov1_r2 && (!res_fp32_r2) && (!res1_p_znan_r2)) ||
                     (res_ov0_r2 && (!res0_p_znan_r2));

wire inf_inf_p1_r2 = (res_inf0_r2 && !res_nan0_r2) ||
                     (res_inf1_r2 && !res_fp32_r2 && !res_nan1_r2);

wire inf_io_p_r2 = inf_inf_p1_r2 || (inf_ovf_p0_r2 && !op_satu_r2);

assign inf_io = inf_io_p_r2 && op_en_r2;

assign res_st = (op_satu_r2 && (inf_inf_p1_r2 || inf_ovf_p0_r2)) && op_en_r2;

assign res_vld = op_en_r2;

endmodule
