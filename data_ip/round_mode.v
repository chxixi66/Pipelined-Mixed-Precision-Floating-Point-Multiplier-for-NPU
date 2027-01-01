//*********************************************************
Company:    Nano-corechip
Department: AI Department
Copyright:  (Copyright c 2025) Nano-corechip. All rights reserved.
            This RTL is the proprietary intellectual property of Nano-corechip. Any reproduction, modification,
            distribution, transmission, display, or use of this module, in whole or in part, without the prior
            written permission of Nano-corechip is strictly prohibited. Violation of this copyright will result
            in legal liability in accordance with applicable laws and regulations.

Module  : round_mode
Function: 根据丢弃位和舍入方式，输出尾数是否需要加 1。
          3'b000 向负无穷舍入
          3'b001 向正无穷舍入
          3'b010 向零舍入
          3'b011 远离零舍入
          3'b100 舍入到最近值，恰好一半时远离零
          3'b101 舍入到最近值，恰好一半时取偶数

Constraint: data 最高位为保留末位，次高位为首个丢弃位，其余位为后续丢弃位。

Version              Change                    Author    Date
V0.1                 Release Module for HM056   Li Ming   2025-06-13
//*********************************************************

module round_mode #(
    parameter RD_DATA_W = 32
) (
    // 舍入使能与符号。sign 为 1 表示负数。
    input                               i_op_en  ,
    input                               i_op_sign,
    // 舍入方式与对齐后的保留末位、丢弃位
    input      [ 3-1 : 0 ]              i_rd_mode,
    input      [ RD_DATA_W-1 : 0 ]      i_data   ,
    // 为 1 时将截取后的尾数加 1，本模块不直接输出舍入后的数值。
    output                              o_res_rd
);

localparam RD_DN  = 3'b000 ;
localparam RD_UP  = 3'b001 ;
localparam RD_TWO = 3'b010 ;
localparam RD_AWO = 3'b011 ;
localparam RD_NOR = 3'b100 ;
localparam RD_NRE = 3'b101 ;

wire [ RD_DATA_W-1 : 0 ] data    = i_data    ;
wire                     sgn_neg = i_op_sign ;
wire                     sgn_pos = !i_op_sign ;

wire rd_dn  = i_rd_mode == RD_DN  ;
wire rd_up  = i_rd_mode == RD_UP  ;
wire rd_awo = i_rd_mode == RD_AWO ;
wire rd_nor = i_rd_mode == RD_NOR ;
wire rd_nre = i_rd_mode == RD_NRE ;

// re_dgt 为保留末位，rd_dgt 为首个丢弃位，sk_bit 表示后续丢弃位中是否含 1。
wire re_dgt  = data[RD_DATA_W-1]   ;
wire rd_dgt  = data[RD_DATA_W-2]   ;
wire sk_bit  = |data[RD_DATA_W-3:0] ;

wire data_n0 = |data[RD_DATA_W-2:0] ;

// gt5 表示丢弃部分超过一半，eql5 表示恰好一半。
// 最近偶数模式在恰好一半且保留末位为 1 时进位，进位后末位成为 0。
wire gt5  = rd_dgt && sk_bit         ;
wire eql5 = rd_dgt && (!sk_bit)      ;

wire rd_is1_0 = (rd_nor || rd_nre)               && gt5   ;
wire rd_is1_1 = ((re_dgt && rd_nre) || rd_nor)   && eql5  ;
wire rd_is1_2 = (rd_dn && sgn_neg) || (rd_up && sgn_pos) || rd_awo ;

// 未使能或丢弃部分全为零时，不产生舍入进位。
assign o_res_rd = i_op_en && data_n0 && (rd_is1_0 || rd_is1_1 || rd_is1_2);

endmodule
