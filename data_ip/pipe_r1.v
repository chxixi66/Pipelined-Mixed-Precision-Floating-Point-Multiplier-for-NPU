/************************************************************************************************\
Company:     Nano-corechip
Department:  AI Department
Copyright:   (Copyright c 2025) Nano-corechip. All rights reserved.
             This RTL is the proprietary intellectual property of Nano-corechip. Any reproduction, modification,
             distribution, transmission, display, or use of this module, in whole or in part, without the prior
             written permission of Nano-corechip is strictly prohibited. Violation of this copyright will result
             in legal liability in accordance with applicable laws and regulations.

Module   : pipe_r1
Function :
           mul_bit pipe with asynchronous reset

Constraint:

Version              Change                    Author    Date
V0.1                 Release Module for HM056   Li Ming   2025-07-10

\************************************************************************************************/

module pipe_r1 #(
    parameter DATA_WIDTH = 32
) (
    input                       clk   ,
    input                       rst_n ,
    input                       en    ,
    input      [DATA_WIDTH-1:0] din   ,
    output     [DATA_WIDTH-1:0] dout
);

reg [DATA_WIDTH-1:0] delay_reg ;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        delay_reg <= {DATA_WIDTH{1'b0}} ;
    end
    else if (en) begin
        delay_reg <= din ;
    end
end

assign dout = delay_reg ;

endmodule
