//#############################################################################
// FP32 x FP16/BF16 -> FP32, fixed round-to-nearest ties-to-even.
// Two elastic stages; clr synchronously discards all buffered transactions.
// Handshake in/out_ prefixes denote port direction relative to this module.
// cfg_* and scalar_dtype belong to the input transaction.
//#############################################################################
module fmul_for_MPU (
    input               clk,
    input               rst_n,
    input               clr,
    input               cfg_satu,
    input               cfg_denor_is0,
    input               scalar_dtype,      // 0: FP16, 1: BF16
    input  [31:0]       fp32_in,
    input  [15:0]       scale_in,
    input               in_vld,
    output              out_rdy,
    input               in_rdy,
    output              out_vld,
    output [31:0]       data_out,
    output              overflow,
    output              underflow,
    output              nan,
    output              inf
);

wire        op_satu  = cfg_satu;
wire        op_dis0  = cfg_denor_is0;
wire        opb_fp16 = !scalar_dtype;
wire        opa_s    = fp32_in[31];
wire [7:0]  opa_e    = fp32_in[30:23];
wire [22:0] opa_m    = fp32_in[22:0];
wire        opb_s    = scale_in[15];
wire [7:0]  opb_e    = opb_fp16 ? {3'b0, scale_in[14:10]} : scale_in[14:7];
wire [22:0] opb_m    = opb_fp16 ? {scale_in[9:0], 13'b0} :
                                  {scale_in[6:0], 16'b0};

//#############################################################################
// CYCLE 0 : single-lane special-value, exponent and LZA path
//#############################################################################
wire opa_e_all1 = &opa_e;
wire opa_e_nt0  = |opa_e;
wire opa_e_is0  = !opa_e_nt0;
wire opa_m_nt0  = |opa_m;
wire opa_m_is0  = !opa_m_nt0;
wire opa_nan = opa_e_all1 && opa_m_nt0;
wire opa_inf = opa_e_all1 && opa_m_is0;
wire opa_z   = opa_e_is0  && opa_m_is0;

wire opb_e_all1 = opb_fp16 ? (&opb_e[4:0]) : (&opb_e);
wire opb_e_nt0  = |opb_e;
wire opb_e_is0  = !opb_e_nt0;
wire opb_m_nt0  = |opb_m;
wire opb_m_is0  = !opb_m_nt0;
wire opb_nan = opb_e_all1 && opb_m_nt0;
wire opb_inf = opb_e_all1 && opb_m_is0;
wire opb_z   = opb_e_is0  && opb_m_is0;

// Input classification describes the operands, not the final output encoding.
wire in_has_nan = opa_nan | opb_nan;
wire in_has_inf = opa_inf | opb_inf;
wire in_has_zero = opa_z | opb_z;
wire in_is_inf_x_zero = (opa_inf & opb_z) || (opb_inf & opa_z);

// NaN is determined before arithmetic, including invalid Inf x zero.
wire result_nan_pre = in_has_nan || in_is_inf_x_zero;
// Carry the precomputed NaN decision and input classification with the controls.
wire [4:0] special_info = {result_nan_pre, in_has_inf, in_has_zero,
                           op_satu, op_dis0};

wire res_s = opa_s ^ opb_s;

// Nonzero subnormals use effective exponent 1; hidden bits use raw fields.
// FP16 then adds 127-15=112; FP32/BF16 add nothing.
// Zero, Inf and NaN classification always uses the raw input fields.
wire [7:0] opa_e_u = (opa_e_is0 && opa_m_nt0) ? 8'd1 : opa_e;
wire [7:0] opb_e_eff = (opb_e_is0 && (opb_fp16 || opb_m_nt0)) ?
                       8'd1 : opb_e;
wire [7:0] opb_e_u = opb_fp16 ? (opb_e_eff + 8'd112) : opb_e_eff;
wire [8:0] exp_sum = {1'b0, opa_e_u} + {1'b0, opb_e_u};

wire [23:0] opa_man = {~opa_e_is0, opa_m};
wire [23:0] opb_man = {~opb_e_is0, opb_m};

// LZA: retain the original leading-zero prediction path.
wire clz_en_a = opa_e_is0 && opa_m_nt0;
wire clz_en_b = opb_e_is0 && opb_m_nt0;
wire [4:0] clz_a, clz_b;
wire clz_a_allz, clz_b_allz;
clz_w8_n #(3) u_clz_a (
    .i_op_en(clz_en_a), .i_data(opa_man),
    .o_clz_num(clz_a), .o_allz(clz_a_allz)
);
clz_w8_n #(3) u_clz_b (
    .i_op_en(clz_en_b), .i_data(opb_man),
    .o_clz_num(clz_b), .o_allz(clz_b_allz)
);
// Predict the left shift needed to place the product's leading one at bit 46.
wire [5:0] pred_clz = clz_a + clz_b;

// Conventional 24x12 split multiplication
// B12 is the FP16/BF16 Q1.10 significand. The input decoder's high alignment
// makes opb_man[23:13] contain hidden bit + ten Q bits for both formats.
wire [11:0] mul_b12 = {1'b0, opb_man[23:13]};
wire [47:0] res0, res1;

imul_f12_handshake u_mul0 (
    .clk(clk), .rst_n(rst_n),
    .i_opa(opa_man[11:0]), .i_opb(mul_b12), .o_res(res0)
);
imul_f12_handshake u_mul1 (
    .clk(clk), .rst_n(rst_n),
    .i_opa(opa_man[23:12]), .i_opb(mul_b12), .o_res(res1)
);

//#############################################################################
// CYCLE 0 -> CYCLE 1 : R1 captures CSA rows and input metadata
//#############################################################################
wire [8:0]  exp_sum_r1;
wire        res_s_r1;
wire [4:0]  special_info_r1;
wire [5:0]  pred_clz_r1;
wire [47:0] res0_r1, res1_r1;
wire        r2_can_accept;

pipe_handshake_clr #(.DATA_WIDTH(117)) u_r1_pipe (
    .clk      (clk),
    .rst_n    (rst_n),
    .clr      (clr),
    .vld_in   (in_vld),
    .rdy_out  (out_rdy),
    .data_in  ({res1, res0, exp_sum, res_s, special_info, pred_clz}),
    .rdy_in   (r2_can_accept),
    .vld_out  (vld_r1),
    .data_out ({res1_r1, res0_r1, exp_sum_r1, res_s_r1, special_info_r1, pred_clz_r1})
);

//#############################################################################
// CYCLE 1 : split multiplication + merge, normalize and prepare unrounded fields
//#############################################################################
// (A hi+B)<<12 + A lo*B. Since B12 has a leading zero, product[35] is
// zero; restoring 13 alignment bits recreates the old 48-bit product layout.
wire [23:0] mul0_r = {res0_r1[47:24] + res0_r1[23:0]};
wire [23:0] mul1_r = {res1_r1[47:24] + res1_r1[23:0]};

wire [23:0] mul_hi_sum   = mul1_r + {12'b0, mul0_r[23:12]};
wire [35:0] man_mul_24x12 = {mul_hi_sum, mul0_r[11:0]};
wire [47:0] man_mul       = {man_mul_24x12[34:0], 13'd0};

//---- Correct the predicted normalization shift using the actual product ----
// Bit 47 has weight 2; bit 46 is the target position of the hidden one.
// bit47   bit46   . bit45 ... bit0
//   2       1      man_part[45:0]

wire m_mul_ov = man_mul[47];
// If this bit is one, the product is >= 2 and needs right normalization.
// If this bit is one, the prediction requests one left shift too many.
// Products >= 2(m_mul_ov=1) use right normalization instead; do not correct their count.

wire left_shift_overpredicted = !m_mul_ov &&
                                man_mul[47 - pred_clz_r1];
wire [5:0] correct_left_shift = left_shift_overpredicted ?
                                (pred_clz_r1 - 6'd1) :
                                pred_clz_r1;
wire use_left_exp_adjust = !m_mul_ov && (!pred_clz_r1);

//---- NORMALIZE: keep the full shift count, including 32 and 33 ----
wire [45:0] left_shifted_fraction = man_mul[45:0] << correct_left_shift;
wire [46:0] normalized_fraction = m_mul_ov ? man_mul[46:0] :
                                  {left_shifted_fraction, 1'b0};
wire [22:0] man_pre = normalized_fraction[46:24];

//---- original FP32 GRS preparation ----
wire [44:0] man_rd_in = {normalized_fraction[24:0], 20'd0};
wire [2:0]  man_grs   = {man_rd_in[44], man_rd_in[43], |man_rd_in[42:0]};
//---- Input exponents are already compensated; only normalize here ----
wire [9:0] res_eadded_clz = -10'd127 - {4'd0, correct_left_shift};
// Right normalization adds one to the exponent; otherwise only remove bias.
wire [9:0] res_eadded_r1 = use_left_exp_adjust ?
                           res_eadded_clz :
                           (m_mul_ov ? -10'sd126 : -10'sd127);

wire signed [9:0] res_exp_unrounded_r1 = $signed({1'b0, exp_sum_r1}) + $signed(res_eadded_r1);

//#############################################################################
// CYCLE 1 -> CYCLE 2 : R2 stores unrounded fields before shared rounding
//#############################################################################
localparam P_R2_WD = 10 + 23 + 2 + 1 + 5;
wire [22:0]       man_pre_r2;
wire signed [9:0] res_exp_unrounded_r2;
wire              res_s_r2;
wire              man_guard_r2, man_sticky_r2;
wire [4:0]        special_info_r2;
wire              result_nan_pre_r2, in_has_inf_r2, in_has_zero_r2;
wire              op_satu_r2, op_dis0_r2;
wire              vld_r2;

pipe_handshake_clr #(.DATA_WIDTH(P_R2_WD)) u_result_p2 (
    .clk      (clk), .rst_n(rst_n), .clr(clr),
    .vld_in   (vld_r1), .rdy_out(r2_can_accept),
    .data_in  ({res_exp_unrounded_r1, man_pre, man_grs[1:0],
                res_s_r1, special_info_r1}),
    .rdy_in   (in_rdy), .vld_out(vld_r2),
    .data_out ({res_exp_unrounded_r2, man_pre_r2,
                man_guard_r2, man_sticky_r2,
                res_s_r2, special_info_r2})
);

//#############################################################################
// CYCLE 2 : shared alignment, RNE, fraction increment and FP32 packing
//#############################################################################
assign {result_nan_pre_r2, in_has_inf_r2, in_has_zero_r2,
        op_satu_r2, op_dis0_r2} = special_info_r2;

// Compute the unrounded biased exponent before selecting the final boundary.
wire res_den = (res_exp_unrounded_r2 <= 10'sd0);

// Normal results use shift 0; underflow results use 1-exponent.
wire [9:0] final_shift_full = res_den ?
    (10'd1 - $unsigned(res_exp_unrounded_r2)) : 10'd0;

// At >=33 all source bits fall off; saturate instead of wrapping the count.
wire [5:0] final_shift = (final_shift_full >= 10'd33) ?
    6'd33 : final_shift_full[5:0];

// Build the unrounded source: hidden one, fraction, guard, sticky, padding.
// [32] hidden one, [31:9] fraction, [8] guard, [7] sticky, [6:0] zeros.
wire [32:0] final_src = {1'b1, man_pre_r2, man_guard_r2,
                         man_sticky_r2, 7'd0};
// This same path provides the final rounding bits for both result types.
wire [32:0] final_sft_res = final_src >> final_shift;

// Select the low bits shifted off the 33-bit source and remember any one.
wire [32:0] final_lost_mask = ~(33'h1ffffffff << final_shift);

// Extract the final fraction and guard; fold all lower bits into sticky.
wire [22:0] final_frac  = final_sft_res[31:9];
wire        final_guard = final_sft_res[8];

wire [5:0]  sticky_w = (final_shift >= 6'd25) ? 6'd32 : final_shift + 6'd8;
wire [32:0] sticky_mask = ~(33'h1ffffffff << sticky_w);
wire        final_sticky = |(final_src & sticky_mask);

wire res_round_up;
round_mode #(3) u_man_rd (
    .i_op_en(vld_r2), .i_op_sign(res_s_r2),
    .i_rd_mode(3'b101),
    .i_data({final_frac[0], final_guard, final_sticky}),
    .o_res_rd(res_round_up)
);

// One shared increment; bit 23 carries into the exponent for either type.
wire [23:0] frac_rounded = {1'b0, final_frac} + {23'd0, res_round_up};
wire [9:0]  final_exp_base = res_den ? 10'd0 : $unsigned(res_exp_unrounded_r2);
wire [9:0]  final_exp = final_exp_base + {9'd0, frac_rounded[23]};

// Detect a nonzero subnormal result after rounding.
wire final_den = (final_exp == 10'd0) && (|frac_rounded[22:0]);

// For cases where the result is NaN, only output +NaN
wire final_s = result_nan_pre_r2 ? 1'b0 : res_s_r2;

// A subnormal carry makes exp=1; a normal carry increments its exponent.
wire [32:0] res_pre = {final_exp, frac_rounded[22:0]};
wire res_zr = in_has_zero_r2 || ((final_exp == 10'd0) && !(|frac_rounded));

// Only finite nonzero multiplication can raise overflow/underflow.
wire finite_nonzero_r2 = !result_nan_pre_r2 && !in_has_inf_r2 && !in_has_zero_r2;
wire finite_ov = finite_nonzero_r2 && (final_exp >= 10'd255);
wire round_inexact = final_guard || final_sticky;
wire ftz_loss = op_dis0_r2 && final_den;

// NaN has priority over input zero and Inf; final_s forces its sign positive.
// cfg_satu clamps both input Inf and finite overflow to the signed maximum.
wire [30:0] res_p = result_nan_pre_r2 ? 31'h7fffffff :
    in_has_zero_r2 ? 31'd0 :
    in_has_inf_r2  ? (op_satu_r2 ? 31'h7f7fffff : 31'h7f80_0000) :
    finite_ov      ? (op_satu_r2 ? 31'h7f7fffff : 31'h7f80_0000) :
    res_zr         ? 31'd0 :
    final_den && op_dis0_r2 ? 31'd0 :
    res_pre[30:0];

assign data_out = {final_s, res_p};

//#############################################################################
// Per-output transaction flags, held with the result during backpressure.
// Underflow: tininess after RNE plus inexact, including loss caused by FTZ.
//#############################################################################
assign out_vld = vld_r2;
assign overflow  = vld_r2 && finite_ov;
assign underflow = vld_r2 && finite_nonzero_r2 && (final_exp == 10'd0) && (final_frac == 23'd0);

assign nan = vld_r2 && (&data_out[30:23]) && (|data_out[22:0]);
assign inf = vld_r2 && (&data_out[30:23]) && (!(|data_out[22:0]));

endmodule
