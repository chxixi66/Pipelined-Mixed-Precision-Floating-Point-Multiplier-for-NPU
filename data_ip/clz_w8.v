/*************************************************************************************\
Company:     Nano-corechip
Department:  AI Department
Copyright:   (Copyright c 2025) Nano-corechip. All rights reserved.
             This RTL is the proprietary intellectual property of Nano-corechip. Any reproduction, modification,
             distribution, transmission, display, or use of this module, in whole or in part, without the prior
             written permission of Nano-corechip is strictly prohibited. Violation of this copyright will result
             in legal liability in accordance with applicable laws and regulations.

Module:      clz_w8
Functio:     1. Before get first one, count the number of zeros in the high bits of an 8-bit int data
Constraint:

Version              Change                    Author    Date
V0.1                 Release Module for HM056   Li Ming   2025/06/13
\*************************************************************************************/

module clz_w8 (
    input                 i_op_en   ,
    input      [7:0]      i_data    ,
    output     [2:0]      o_clz_num ,
    output                o_allz
);

wire [7:0] op_in = i_data & {8{i_op_en}} ;

wire clz_1 = op_in[7:6] == 2'b01   ;
wire clz_2 = op_in[7:5] == 3'b001  ;
wire clz_3 = op_in[7:4] == 4'b0001 ;

wire hl_is0 = !(|op_in[7:4])      ;

wire clz_5 = hl_is0 & op_in[3:2] == 2'b01   ;
wire clz_6 = hl_is0 & op_in[3:1] == 3'b001  ;
wire clz_7 = hl_is0 & op_in[3:0] == 4'b0001 ;

wire clz_b0 = clz_1 | clz_3 | clz_5 | clz_7 ;
wire clz_b1 = clz_2 | clz_3 | clz_6 | clz_7 ;
wire clz_b2 = hl_is0 ;

// 0
assign o_allz    = !(|op_in)          ;
assign o_clz_num = {clz_b2, clz_b1, clz_b0} ;

endmodule
