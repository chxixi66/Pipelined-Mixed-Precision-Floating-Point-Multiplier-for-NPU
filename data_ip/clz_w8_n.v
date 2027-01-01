/**************************************************************************************\
Company:     Nano-corechip
Department:  AI Department
Copyright:   (Copyright c 2025) Nano-corechip. All rights reserved.
             This RTL is the proprietary intellectual property of Nano-corechip. Any reproduction, modification,
             distribution, transmission, display, or use of this module, in whole or in part, without the prior
             written permission of Nano-corechip is strictly prohibited. Violation of this copyright will result
             in legal liability in accordance with applicable laws and regulations.

Module:      clz_w8_n
Functio:     1. Before get first one, count the number of zeros in the high bits of data
Constraint:

Version              Change                    Author    Date
V0.1                 Release Module for HM056   Li Ming   2025/06/13
\**************************************************************************************/

module clz_w8_n #(
    parameter P_W8_NUM = 1   // range(2,6)
) (
    input                        i_op_en   ,
    input      [8*P_W8_NUM-1:0]  i_data    ,
    output     [1+P_W8_NUM  :0]  o_clz_num ,
    output                       o_allz
);

genvar i;

wire [8*P_W8_NUM-1:0]  op_clz_in  ;
wire [1+P_W8_NUM  :0]  clz_num_wn8 ;
wire [3*P_W8_NUM-1:0]  clz_num_w8 ;
wire [P_W8_NUM-1  :0]  allz_w8    ;

generate
    for (i=0;i<P_W8_NUM;i=i+1) begin : gen_clz_w8
        assign op_clz_in[(i+1)*8-1:i*8] = i_data[(P_W8_NUM-i)*8-1:(P_W8_NUM-i-1)*8]; //high
        clz_w8 u0_clz_w8 (
            .i_op_en  ( i_op_en                        ),
            .i_data   ( op_clz_in[(i+1)*8-1:i*8]       ),
            .o_clz_num( clz_num_w8[(i+1)*3-1:i*3]      ),
            .o_allz   ( allz_w8[i]                     )
        );
    end
endgenerate

wire [6*3-1:0]  clz_num_w8_use = { {(18-3*P_W8_NUM){1'd0}}, clz_num_w8 } ;
reg  [7    :0]  clz_num_use    ;
wire [5    :0]  allz_w8_use    = { {(6-P_W8_NUM){1'b1}}, allz_w8 } ;

always @(*) begin
    if      (!allz_w8_use[0])                       clz_num_use = { 5'd0 ,                  clz_num_w8_use[ 2: 0] };
    else if (allz_w8_use[1:0]==2'b01)               clz_num_use = { 4'd0 ,1'b1         ,clz_num_w8_use[ 5: 3] };
    else if (allz_w8_use[2:0]==3'b011)              clz_num_use = { 3'd0 ,2'b10        ,clz_num_w8_use[ 8: 6] };
    else if (allz_w8_use[3:0]==4'b0111)             clz_num_use = { 3'd0 ,2'b11        ,clz_num_w8_use[11: 9] };
    else if (allz_w8_use[4:0]==5'b01111)            clz_num_use = { 2'd0 ,3'b100       ,clz_num_w8_use[14:12] };
    else if (allz_w8_use[5:0]==6'b011111)           clz_num_use = { 2'd0 ,3'b101       ,clz_num_w8_use[17:15] };
    else                                            clz_num_use =   8'd0 ;
end

assign o_allz    = &allz_w8 ;
assign o_clz_num = clz_num_use[1+P_W8_NUM:0] ;

endmodule
