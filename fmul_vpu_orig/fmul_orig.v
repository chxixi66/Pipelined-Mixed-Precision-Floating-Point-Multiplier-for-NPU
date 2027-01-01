//************************************************************************************************\
Company  : Nano-corechip
Department: AI Department
Copyright: (Copyright c 2025) Nano-corechip. All rights reserved.
           This RTL is the proprietary intellectual property of Nano-corechip. Any reproduction, modification,
           distribution, transmission, display, or use of this module, in whole or in part, without the prior
           written permission of Nano-corechip is strictly prohibited. Violation of this copyright will result
           in legal liability in accordance with applicable laws and regulations.

Module   : bitwise logic

Function :
           FP16 * FP16 = FP16
           FP16 * FP16 = FP32
           FP16 * FP32 = FP32 add@251203
           BF16 * BF16 = BF16
           BF16 * BF16 = FP32
           BF16 * FP16 = FP32 add@251203
           FP32 * FP32 = FP32

Constraint:

Version      Change                    Auther      Date
V0.1         Release Module for HM056  Liming      2025-06-16
//************************************************************************************************/

module fmul (
//I
    input                clk       ,
    input                rst_n     ,

    input                i_op_en   ,
    input                i_op_satu ,
    input   [3-1:0]      i_op_rm   ,
//type
    input                i_opa_fp16,

    input                i_opb_fp16,

    input                i_res_fp16,
    input                i_res_bf16,
    input                i_res_fp32,

//sign
    input                i_opa_s0   ,
    input                i_opa_s1  ,

    input                i_opb_s0  ,
    input                i_opb_s1  ,

// M E
    input   [8-1:0]      i_opa_e0  ,
    input   [8-1:0]      i_opa_e1  ,

    input   [23-1:0]     i_opa_m0  ,
    input   [10-1:0]     i_opa_m1  ,

    input   [8-1:0]      i_opb_e0  ,
    input   [8-1:0]      i_opb_e1  ,

    input   [23-1:0]     i_opb_m0  ,
    input   [10-1:0]     i_opb_m1  ,
//O
    output               o_nan_in  ,
    output               o_inf_io  ,
    output               o_res_st   ,
    output               o_res_rd_nt0,

    output               o_res_vld  ,
    output  [32-1:0]     o_res
);

wire         op_en    = i_op_en    ;
wire         op_satu  = i_op_satu  ;
wire [3-1:0] op_rm    = i_op_rm    ;
//type
wire         opa_fp16  = i_opa_fp16;

wire         opb_fp16  = i_opb_fp16;

wire         res_fp16  = i_res_fp16;
wire         res_bf16  = i_res_bf16;
wire         res_fp32  = i_res_fp32;

//sign
wire         opa_s0    = i_opa_s0;
wire         opa_s1    = i_opa_s1;

wire         opb_s0    = i_opb_s0;
wire         opb_s1    = i_opb_s1;

// M E
wire [8-1:0]  opa_e0   = i_opa_e0;
wire [8-1:0]  opa_e1  = i_opa_e1;

wire [23-1:0] opa_m0   = i_opa_m0;
wire [10-1:0] opa_m1   = i_opa_m1;

wire [8-1:0]  opb_e0   = i_opb_e0;
wire [8-1:0]  opb_e1   = i_opb_e1;

wire [23-1:0] opb_m0   = i_opb_m0;
wire [10-1:0] opb_m1   = i_opb_m1;
//O
wire         nan_in    ;
wire         inf_io    ;
wire         res_st    ;
wire         res_rd_nt0 ;
wire         res_vld   ;
wire [32-1:0] res_o    ;

assign o_nan_in    = nan_in    ;
assign o_inf_io    = inf_io    ;
assign o_res_st    = res_st    ;
assign o_res_rd_nt0 = res_rd_nt0;
assign o_res_vld   = res_vld   ;
assign o_res       = res_o     ;

wire op_en_r1 ;
wire op_en_r2 ;
wire op_en_r3 ;

//spec value
wire opa_e0_all1 = opa_fp16 ? (&opa_e0[4:0]) : (&opa_e0);
wire opa_e1_all1 = opa_fp16 ? (&opa_e1[4:0]) : (&opa_e1);

wire opa_e0_nt0  = (|opa_e0);
wire opa_e1_nt0  = (|opa_e1);

wire opa_e0_is0  = (!opa_e0_nt0);
wire opa_e1_is0  = (!opa_e1_nt0);

wire opa_m0_nt0  = (|opa_m0   );
wire opa_m1_nt0  = (|opa_m1    );

wire opa_m0_is0  = (!opa_m0_nt0);
wire opa_m1_is0  = (!opa_m1_nt0);

//opb
wire opb_e0_all1 = opb_fp16 ? (&opb_e0[4:0]) : (&opb_e0);
wire opb_e1_all1 = opb_fp16 ? (&opb_e1[4:0]) : (&opb_e1);

wire opb_e0_nt0  = (|opb_e0);
wire opb_e1_nt0  = (|opb_e1);

wire opb_e0_is0  = (!opb_e0_nt0);
wire opb_e1_is0  = (!opb_e1_nt0);

wire opb_m0_nt0  = (|opb_m0  );
wire opb_m1_nt0  = (|opb_m1   );

wire opb_m0_is0  = (!opb_m0_nt0);
wire opb_m1_is0  = (!opb_m1_nt0);

//spec
wire opa_nan0  = opa_e0_all1&&opa_m0_nt0;
wire opa_nan1  = opa_e1_all1&&opa_m1_nt0;

wire opa_inf0  = opa_e0_all1&&opa_m0_is0;
wire opa_inf1  = opa_e1_all1&&opa_m1_is0;

wire opa_z0    = opa_e0_is0&&opa_m0_is0;
wire opa_z1    = opa_e1_is0&&opa_m1_is0;

//opb
wire opb_nan0  = opb_e0_all1&&opb_m0_nt0;
wire opb_nan1  = opb_e1_all1&&opb_m1_nt0;

wire opb_inf0  = opb_e0_all1&&opb_m0_is0;
wire opb_inf1  = opb_e1_all1&&opb_m1_is0;

wire opb_z0    = opb_e0_is0&&opb_m0_is0;
wire opb_z1    = opb_e1_is0&&opb_m1_is0;

//wire opb_den0 = opb_e0_is0&&opb_m0_nt0;
//wire opb_den1 = opb_e1_is0&&opb_m1_nt0;

//res_sign
wire res0_s = opa_s0 ^ opb_s0;
wire res1_s = opa_s1 ^ opb_s1;

//spec value
wire res_inf0 = opa_inf0 | opb_inf0;  // nan>inf
wire res_inf1 = opa_inf1 | opb_inf1;

wire res0_z_1 = (opa_inf0 & opb_z0) | (opa_z0 & opb_inf0);  // 0*Inf=NaN
wire res1_z_1 = (opa_inf1 & opb_z1) | (opa_z1 & opb_inf1);

wire res0_nan_0 = opa_nan0 | opb_nan0 ;
wire res1_nan_0 = opa_nan1 | opb_nan1 ;

wire res_nan0  = res0_nan_0;
wire res_nan1  = res1_nan_0;

wire res_z0    = opa_z0 | opb_z0 | res0_z_1;  // nan>inf>z
wire res_z1    = opa_z1 | opb_z1 | res1_z_1;

//wire opa_den0 = opa_e0_is0 & opa_m0_nt0;  // denormal
//wire opa_den1 = opa_e1_is0 & opa_m1_nt0;
//wire opb_den0 = opb_e0_is0 & opb_m0_nt0;
//wire opb_den1 = opb_e1_is0 & opb_m1_nt0;

//exp add
//prec diff
//wire    opa_e8   = opa_bf16||opa_fp32 ;
//wire    opb_e8   = opb_bf16||opb_fp32

wire    res_e8   = res_bf16||res_fp32;
wire    opa_edf  = opa_fp16&&res_e8  ;
wire    opb_edf  = opb_fp16&&res_e8  ;

wire [8-1:0] opa_e0_u = opa_edf ? {opa_e0[4],{3{!opa_e0[4]}},opa_e0[3:0]} :
                                 opa_e0[7:0];
wire [8-1:0] opa_e1_u = opa_edf ? {opa_e1[4],{3{!opa_e1[4]}},opa_e1[3:0]} :
                                 opa_e1[7:0];
wire [8-1:0] opb_e0_u = opb_edf ? {opb_e0[4],{3{!opb_e0[4]}},opb_e0[3:0]} :
                                 opb_e0[7:0];
wire [8-1:0] opb_e1_u = opb_edf ? {opb_e1[4],{3{!opb_e1[4]}},opb_e1[3:0]} :
                                 opb_e1[7:0];

wire [9-1:0] exp0_sum  = opa_e0_u + opb_e0_u  ;
wire [9-1:0] exp1_sum  = opa_e1_u + opb_e1_u  ;

//wire [8:0] exp0_sum = opa_e0_eff + opb_e0_eff;
//wire [8:0] exp1_sum = opa_e1_eff + opb_e1_eff;

//pipe2 e_sum_p
wire [9-1:0] exp0_sum_r1 ,exp1_sum_r1 ;
wire [9-1:0] exp0_sum_r2 ,exp1_sum_r2 ;
wire res_z0_p_r1 ,res_z1_p_r1 ;
wire res_z0_p_r2 ,res_z1_p_r2 ;
wire res_z0_p_r3 ,res_z1_p_r3 ;

localparam P02_WD = 9*2 + 1*2;
pipe_r1 #(P02_WD) u0_esum_p1 (.clk(clk), .rst_n(rst_n), .en(op_en  ),
                              .din ({exp1_sum  ,exp0_sum  ,res_z1   ,res_z0    }),
                              .dout({exp1_sum_r1,exp0_sum_r1,res_z1_p_r1,res_z0_p_r1 })  );
pipe_r1 #(P02_WD) u0_esum_p2 (.clk(clk), .rst_n(rst_n), .en(op_en_r1),
                              .din ({exp1_sum_r1,exp0_sum_r1,res_z1_p_r1,res_z0_p_r1 }),
                              .dout({exp1_sum_r2,exp0_sum_r2,res_z1_p_r2,res_z0_p_r2 })  );

//man_mul
wire [23:0] opa_man0  = {!opa_e0_is0 , opa_m0};
wire [23:0] opb_man0  = {!opb_e0_is0 , opb_m0};
wire [47:0] man0_mul_r2  ;

wire [10:0] opa_man1  = {!opa_e1_is0 , opa_m1};
wire [10:0] opb_man1  = {!opb_e1_is0 , opb_m1};
wire [23:0] man1_mul_r2_p ;
wire [21:0] man1_mul_r2  =man1_mul_r2_p[21:0];

wire m0_mul_ov_r2 = man0_mul_r2[47] ;
wire m1_mul_ov_r2 = man1_mul_r2[21] ;

wire m0_mul_ud_r2 = man0_mul_r2[47:46]==2'd0 ;
wire m1_mul_ud_r2 = man1_mul_r2[21:20]==2'd0 ;

wire m0_clz_en_r2 = m0_mul_ud_r2 ;
wire m1_clz_en_r2 = m1_mul_ud_r2 ;

wire [7:0] m0_mul_znum_r2  ;
wire [4:0] m1_mul_znum_r2  ;

wire       m1_mul_allz_r2,m0_mul_allz_r2 ;

//pipe spec & op
wire        res0_s_r1  , res0_s_r2  , res0_s_r3 ;
wire        res1_s_r1  , res1_s_r2  , res1_s_r3 ;
wire        res_fp16_r1, res_fp16_r2, res_fp16_r3 ;
wire        res_bf16_r1, res_bf16_r2, res_bf16_r3 ;
wire        res_fp32_r1, res_fp32_r2, res_fp32_r3 ;
wire [3-1:0] op_rm_r1  , op_rm_r2   , op_rm_r3 ;

localparam P03_WD  = 5+3;
pipe_r1 #(P03_WD) u0_p03_p1  (.clk(clk), .rst_n(rst_n), .en(op_en  ),
                    .din ({op_rm   ,res_fp32  ,res_bf16  ,res_fp16  ,res1_s  ,res0_s   }),
                    .dout({op_rm_r1,res_fp32_r1,res_bf16_r1,res_fp16_r1,res1_s_r1,res0_s_r1}));
pipe_r1 #(P03_WD) u0_p03_p2  (.clk(clk), .rst_n(rst_n), .en(op_en_r1),
                    .din ({op_rm_r1,res_fp32_r2,res_bf16_r2,res_fp16_r2,res1_s_r2,res0_s_r2}),
                    .dout({op_rm_r2,res_fp32_r2,res_bf16_r2,res_fp16_r2,res1_s_r2,res0_s_r2}));
pipe_r1 #(P03_WD) u0_p03_p3  (.clk(clk), .rst_n(rst_n), .en(op_en_r2),
                    .din ({op_rm_r2,res_fp32_r2,res_bf16_r2,res_fp16_r2,res1_s_r2,res0_s_r2}),
                    .dout({op_rm_r3,res_fp32_r3,res_bf16_r3,res_fp16_r3,res1_s_r3,res0_s_r3}));

wire res_inf1_r3, res_inf0_r3 ;
wire res_nan1_r3, res_nan0_r3 ;
//wire    res_z1_r3 , res_z0_r3 ;

wire op_satu_r3 ;

//man_pre
wire [45:0] m0_mul_rsft_r2=man0_mul_r2[45:0] << m0_mul_znum_r2 ;
wire [19:0] m1_mul_rsft_r2=man1_mul_r2[19:0] << m1_mul_znum_r2 ;

wire [46:0] m0_mul_merg_r2= m0_mul_ov_r2 ?  man0_mul_r2[46:0]    :
                             m0_clz_en_r2 ? {m0_mul_rsft_r2  ,1'd0}:
                             {man0_mul_r2[45:0],1'd0};

wire [20:0] m1_mul_merg_r2= m1_mul_ov_r2 ?  man1_mul_r2[20:0]    :
                             m1_clz_en_r2 ? {m1_mul_rsft_r2  ,1'd0}:
                             {man1_mul_r2[19:0],1'd0};

wire [22:0] man0_pre_r2  = m0_mul_merg_r2[46:24] ;
wire [ 9:0] man1_pre_r2  = m1_mul_merg_r2[20:11] ;

wire [44:0] man0_rd_in_r2 = res_bf16_r2  ? {m0_mul_merg_r2[40:0], 4'd0}://[46:40]
                            res_fp16_r2  ? {m0_mul_merg_r2[37:0], 7'd0}://[46:37]
                                         {m0_mul_merg_r2[24:0],20'd0};//[46:24]
wire [18:0] man1_rd_in_r2 = res_bf16_r2  ? {m1_mul_merg_r2[14:0], 4'd0}://[20:14]
                                         {m1_mul_merg_r2[11:0], 7'd0};//[20:11]

//add pipe------------------------------------------------------------------@20260228
wire [33-1:0] res0_add_r2  ={1'd0,exp0_sum_r2,man0_pre_r2}        ;
wire [20-1:0] res1_add_r2  ={1'd0,exp1_sum_r2,man1_pre_r2}        ;

wire [10-1:0] res0_eadded_r2 = m0_clz_en_r2  ? (~m0_mul_znum_r2+1) :
                             {{3{1'd1}},{3{res_fp16_r2}},2'd0,m0_mul_ov_r2,(!m0_mul_ov_r2)} ;//{1'd1,{3{res_fp16}},4'd1+m0_mul_ov}//-127()
wire [10-1:0] res1_eadded_r2 = m1_clz_en_r2  ? (~m1_mul_znum_r2+1) :
                             {{3{1'd1}},{3{res_fp16_r2}},2'd0,m1_mul_ov_r2,(!m1_mul_ov_r2)} ;

//wire [9:0] res0_eadded_clz = (res_fp16_r2 ? -10'd15 : -10'd127) - {2'd0, m0_mul_znum_r2};
//wire [9:0] res0_eadded_r2 = m0_clz_en_r2 ? res0_eadded_clz :
//                         {{3{1'd1}},{3{res_fp16_r2}},2'd0, m0_mul_ov_r2, ~m0_mul_ov_r2};
//wire [9:0] res1_eadded_clz = (res_fp16_r2 ? -10'd15 : -10'd127) - {5'd0, m1_mul_znum_r2};
//wire [9:0] res1_eadded_r2 = m1_clz_en_r2 ? res1_eadded_clz :
//                         {{3{1'd1}},{3{res_fp16_r2}},2'd0, m1_mul_ov_r2, ~m1_mul_ov_r2};

wire [ 3-1:0] man0_rd_in_r2_u = {man0_rd_in_r2[44],man0_rd_in_r2[43],|man0_rd_in_r2[42:0]};//pipe
wire [ 3-1:0] man1_rd_in_r2_u = {man1_rd_in_r2[18],man1_rd_in_r2[17],|man1_rd_in_r2[16:0]};//pipe

wire [32-1:0] res0_add_r2_u  = res0_add_r2[32:0]    ;//pipe
wire [19-1:0] res1_add_r2_u  = res1_add_r2[19:0]    ;//pipe

wire [ 3-1:0] man0_rd_in_r3_u ;
wire [ 3-1:0] man1_rd_in_r3_u ;
wire [ 3-1:0] man0_rd_in_r3  ;
wire [ 3-1:0] man1_rd_in_r3  ;
wire [32-1:0] res0_add_r3_p  ;
wire [19-1:0] res1_add_r3_p  ;

wire [33-1:0] res0_add_r3   = {1'd0,res0_add_r3_p}  ;
wire [20-1:0] res1_add_r3   = {1'd0,res1_add_r3_p}  ;

wire [10-1:0] res0_eadded_r3;
wire [10-1:0] res1_eadded_r3;

//pipe aft
wire       man0_rd_r3  ;
wire       man1_rd_r3  ;

wire b16_rd0_r3  = man0_rd_r3&&res_bf16_r3 ;
wire b16_rd1_r3  = man1_rd_r3&&res_bf16_r3 ;
wire f16_rd0_r3  = man0_rd_r3&&res_fp16_r3 ;
wire f16_rd1_r3  = man1_rd_r3&&res_fp16_r3 ;
wire f32_rd0_r3  = man0_rd_r3&&res_fp32_r3 ;

wire [23-1:0] res0_madded_r3={2'd0,1'd0,3'd0,b16_rd0_r3,2'd0,f16_rd0_r3,12'd0,f32_rd0_r3 } ;
wire [10-1:0] res1_madded_r3={2'd0,1'd0,3'd0,b16_rd1_r3,2'd0,f16_rd1_r3}          ;

wire [33-1:0] res0_added_r3 ={res0_eadded_r3,res0_madded_r3}  ;
wire [20-1:0] res1_added_r3 ={res1_eadded_r3,res1_madded_r3}  ;

//sum------------------------
wire [33-1:0] res0_pre_r3  = res0_add_r3 + res0_added_r3    ;//pp sum
wire [20-1:0] res1_pre_r3  = res1_add_r3 + res1_added_r3    ;

wire res0_den_r3  = res0_pre_r3[32]        ;
wire res1_den_r3  = res1_pre_r3[19]        ;

wire res_z0_r3    = res_z0_p_r3 || res0_den_r3 ;
wire res_z1_r3    = res_z1_p_r3 || res1_den_r3 ;

localparam P23_WD       = 3*2+32+19+10*2+2;
pipe_r1 #(P23_WD) u0_sres (.clk(clk), .rst_n(rst_n), .en(op_en_r2),
                    .din ({man1_rd_in_r2_u ,man0_rd_in_r2_u ,
                           res1_add_r2_u  ,res0_add_r2_u  ,
                           res1_eadded_r2 ,res0_eadded_r2  ,
                           res_z1_p_r2    ,res_z0_p_r2     }),
                    .dout({man1_rd_in_r3_u ,man0_rd_in_r3_u ,
                           res1_add_r3_p  ,res0_add_r3_p  ,
                           res1_eadded_r3 ,res0_eadded_r3  ,
                           res_z1_p_r3    ,res_z0_p_r3     }) );

wire res_ov_00_r3_p= res_fp16_r3 ?res0_pre_r3[28]:res0_pre_r3[31]  ;//[30:23]|[22:0]
wire res_ov_10_r3_p= res_fp16_r3 ?res1_pre_r3[15]:res1_pre_r3[18]  ;

wire res_ov_00_r3  = (!res0_pre_r3[32]) && res_ov_00_r3_p ;
wire res_ov_10_r3  = (!res1_pre_r3[19]) && res_ov_10_r3_p ;

wire res_ov_01_r3  = res_fp16_r3 ? (res0_pre_r3[27:23]) : (&res0_pre_r3[30:23]) ;
wire res_ov_11_r3  = res_fp16_r3 ? (res1_pre_r3[14:10]) : (&res1_pre_r3[17:10]) ;

wire res_ov0_r3    = res_inf0_r3 || res_ov_00_r3 || res_ov_01_r3 ;
wire res_ov1_r3    = res_inf1_r3 || res_ov_10_r3 || res_ov_11_r3 ;

wire res_zr_0_r3  = res_fp16_r3 ?(!(|res0_pre_r3[27:23])):(!(|res0_pre_r3[30:23])) ;
wire res_zr_1_r3  = res_fp16_r3 ?(!(|res1_pre_r3[14:10])):(!(|res1_pre_r3[17:10])) ;

wire man0_lin1_r3  ;
wire man1_lin1_r3  ;

wire res_zr1_0_r3  = man0_lin1_r3 ;
wire res_zr1_1_r3  = man1_lin1_r3 ;

wire res_zr0_r3_p  = res_zr_0_r3&&(!res_ov_00_r3)   ;
wire res_zr1_r3_p  = res_zr_1_r3&&(!res_ov_10_r3)   ;

wire res_zr0_r3    = res_zr0_r3  || res_zr0_r3_p ;//(res_zr_0_r3&&(!res_ov_00_r3))
wire res_zr1_r3    = res_zr1_r3  || res_zr1_r3_p ;//(res_zr_1_r3&&(!res_ov_10_r3))

wire res0_p_znan_r3= res_nan0_r3||res_zr0_r3 ;
wire res1_p_znan_r3= res_nan1_r3||res_zr1_r3 ;

wire [30:0] res0_p_r3  =//(res_nan0_r3||res_zr0_r3)? {{7{res_nan0_r3}},res_nan0_r3||res_zr1_0_r3,{23{res_nan0_r3}}} }
                         res0_p_znan_r3  ? {{7{res_nan0_r3}},res_nan0_r3||res_zr1_0_r3,{23{res_nan0_r3}}} :
                         res_ov0_r3      ? {{7{1'd1}},(!op_satu_r3),{23{op_satu_r3}}}  :
                         res0_pre_r3[30:0] ;

wire [17:0] res1_p_r3  =//(res_nan1_r3||res_zr1_r3)? {{7{res_nan1_r3}},res_nan1_r3||res_zr1_1_r3,{10{res_nan1_r3}}} }
                         res1_p_znan_r3  ? {{7{res_nan1_r3}},res_nan1_r3||res_zr1_1_r3,{10{res_nan1_r3}}} :
                         res_ov1_r3      ? {{7{1'd1}},{10{op_satu_r3}}}  :
                         res1_pre_r3[17:0] ;

//O
assign nan_in  = ((res_nan1  && (!res_fp32  ))||res_nan0   )&&op_en ;

wire inf_io_r3_p0 = (res_ov1_r3&&(!res_fp32_r3)&&(!res1_p_znan_r3)) ||
                    (res_ov0_r3&&(!res0_p_znan_r3) ) ;
wire inf_io_r3_p1 = res_inf0_r3 ||(res_inf1_r3&&(!res_fp32_r3 )) ;
wire inf_io_r3_p  = inf_io_r3_p0 || inf_io_r3_p1 ;

assign inf_io  = inf_io_r3_p &&op_en_r3 ;
assign res_st  = inf_io_r3_p0&&op_satu_r3 &&op_en_r3 ;

assign res_rd_nt0 = ( ((res1_s_r3&&(res1_den_r3||res_zr1_r3_p))||(man1_rd_r3 &&(!res_fp32_r3)) ) ||
                     ( (res0_s_r3&&(res0_den_r3||res_zr0_r3_p))|| man0_rd_r3          )
                    )&&op_en_r3                          ;//nt pipe

assign res_vld  = op_en_r3 ;

assign res_o  = res_fp32_r3 ? {res0_s_r3,res0_p_r3} :
                res_fp16_r3 ? {res1_s_r3,res1_p_r3[14:0],res0_s_r3,res0_p_r3[27:13]} :
                              {res1_s_r3,res1_p_r3[17:3],res0_s_r3,res0_p_r3[30:16]} ;

wire [5-1:0] spc_p0_din , spc_p3_dout_r1, spc_p3_dout_r2, spc_p3_dout_r3 ;
pipe_r1  #(5    ) u0_spc_pipe1 (.clk(clk), .rst_n(rst_n), .en(op_en  ), .din (spc_p0_din  ), .dout (spc_p3_dout_r1) );
pipe_en_r1 #(5  ) u0_spc_pipe2 (.clk(clk), .rst_n(rst_n),          .din (spc_p3_dout_r1), .dout (spc_p3_dout_r2) );
pipe_en_r1 #(5  ) u0_spc_pipe3 (.clk(clk), .rst_n(rst_n),          .din (spc_p3_dout_r2), .dout (spc_p3_dout_r3) );

assign spc_p0_din = {res_nan1,res_nan0,
                     res_inf1,res_inf0,op_satu    } ;

assign {res_nan1_r3,res_nan0_r3,
        res_inf1_r3,res_inf0_r3,op_satu_r3 } = spc_p3_dout_r3 ;

//ins--------------------------------------------------------------------------
//op_en
pipe_en_r1 #(1  ) u0_en_p1    (.clk(clk), .rst_n(rst_n), .din (op_en   ), .dout (op_en_r1) );
pipe_en_r1 #(1  ) u0_en_p2    (.clk(clk), .rst_n(rst_n), .din (op_en_r1 ), .dout (op_en_r2) );
pipe_en_r1 #(1  ) u0_res_vld  (.clk(clk), .rst_n(rst_n), .din (op_en_r2 ), .dout (op_en_r3) );

//spec
imul_f12 u0_fmul24 (.clk(clk), .rst_n(rst_n), .i_op_en(op_en), .i_op_en_r1(op_en_r1), .i_opa (   opa_man0  ), .i_opb (    opb_man0  ),
.o_res (man0_mul_r2   ) );
imul_f12 u0_fmul12 (.clk(clk), .rst_n(rst_n), .i_op_en(op_en), .i_op_en_r1(op_en_r1), .i_opa ({1'd0,opa_man1}), .i_opb ({1'd0,opb_man1}),
.o_res (man1_mul_r2_p ) );

//wire       man0_lin1_p0   = &man0_mul_r2[45:37]      ;
//wire       man0_lin1_p1   =(&man0_mul_r2[36:34])&&man0_lin1_p0 ;
//wire       man0_lin1_p3   =(&man0_mul_r2[34:23])&&man0_lin1_p1 ;

wire       man0_lin1_r2_p  = ( &man0_mul_r2[46:39])      &&
                             ( res_bf16_r2 || (&man0_mul_r2[38:36]) )&&
                             ((!res_fp32_r2)||(&man0_mul_r2[35:23]) )      ;

wire       exp0_lin1_r2_p  = res_fp16_r2 ? (exp0_sum_r2 == 9'd15) : (exp0_sum_r2 == 9'd127) ;

wire       man1_lin1_r2_p  = ( &man1_mul_r2_p[20:13])      &&
                             ( res_bf16_r2 || (&man1_mul_r2_p[13:10]) ) ;
wire       exp1_lin1_r2_p  = res_fp16_r2 ? (exp1_sum_r2 == 9'd15) : (exp1_sum_r2 == 9'd127) ;

wire       man0_lin1_r2  = man0_lin1_r2_p&&exp0_lin1_r2_p ;
wire       man1_lin1_r2  = man1_lin1_r2_p&&exp1_lin1_r2_p ;
pipe_r1  #(1) u0_man0_lin1_r3 (.clk(clk), .rst_n(rst_n), .en(op_en_r2), .din (man0_lin1_r2), .dout (man0_lin1_r3) );
pipe_r1  #(1) u0_man1_lin1_r3 (.clk(clk), .rst_n(rst_n), .en(op_en_r2), .din (man1_lin1_r2), .dout (man1_lin1_r3) );

//clz_ins
wire  [47:0] u0_clz_in_m0_r2  = {man0_mul_r2[46:0],1'd0}  ;
wire  [23:0] u1_clz_in_m0_r2  = {man1_mul_r2[20:0],3'd0}  ;

clz_w8_n #(6) u0_m0_clz(.i_op_en(m0_clz_en_r2),.i_data(u0_clz_in_m0_r2),.o_clz_num(m0_mul_znum_r2),.o_allz(m0_mul_allz_r2));
clz_w8_n #(3) u1_m1_clz(.i_op_en(m1_clz_en_r2),.i_data(u1_clz_in_m0_r2),.o_clz_num(m1_mul_znum_r2),.o_allz(m1_mul_allz_r2));

round_mode#(3)u0_man0_rd(.i_op_en(op_en_r3), .i_op_sign(res0_s_r3), .i_rd_mode(op_rm_r3), .i_data(man0_rd_in_r3_u), .o_res_rd(man0_rd_r3));
round_mode#(3)u1_man1_rd(.i_op_en(op_en_r3), .i_op_sign(res1_s_r3), .i_rd_mode(op_rm_r3), .i_data(man1_rd_in_r3_u), .o_res_rd(man1_rd_r3));

endmodule
