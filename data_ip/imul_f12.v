module imul_f12 (
    input                 clk,
    input                 rst_n,
    input                 i_op_en,
    input      [12-1:0]   i_opa,
    input      [12-1:0]   i_opb,
    output     [24-1:0]   o_res
);

wire [12-1:0] opa = i_opa;
wire [12-1:0] opb = i_opb;

//========== radix-4 Booth: unsigned multiplier zero-extended to 13b -> 7 groups ==
wire [12:0] b13 = {1'b0, opb};
wire [2:0] sel0 = {b13[1], b13[0], 1'b0};
wire [2:0] sel1 = {b13[3], b13[2], b13[1]};
wire [2:0] sel2 = {b13[5], b13[4], b13[3]};
wire [2:0] sel3 = {b13[7], b13[6], b13[5]};
wire [2:0] sel4 = {b13[9], b13[8], b13[7]};
wire [2:0] sel5 = {b13[11], b13[10], b13[9]};
wire [2:0] sel6 = {1'b0, b13[12], b13[11]};

// A and 2A, 14b (bit13 always 0)
wire [13:0] a_x1 = {2'b00, opa};
wire [13:0] a_x2 = {1'b0, opa, 1'b0};

//------------ group 0 ------------
wire is2_0 = (sel0 == 3'b011) | (sel0 == 3'b100);
wire is0_0 = (sel0 == 3'b000) | (sel0 == 3'b111);
wire neg0  = (sel0 == 3'b100) | (sel0 == 3'b101) | (sel0 == 3'b110);
wire [13:0] mag0 = {14{~is0_0}} & (is2_0 ? a_x2 : a_x1);

//------------ group 1 ------------
wire is2_1 = (sel1 == 3'b011) | (sel1 == 3'b100);
wire is0_1 = (sel1 == 3'b000) | (sel1 == 3'b111);
wire neg1  = (sel1 == 3'b100) | (sel1 == 3'b101) | (sel1 == 3'b110);
wire [13:0] mag1 = {14{~is0_1}} & (is2_1 ? a_x2 : a_x1);

//------------ group 2 ------------
wire is2_2 = (sel2 == 3'b011) | (sel2 == 3'b100);
wire is0_2 = (sel2 == 3'b000) | (sel2 == 3'b111);
wire neg2  = (sel2 == 3'b100) | (sel2 == 3'b101) | (sel2 == 3'b110);
wire [13:0] mag2 = {14{~is0_2}} & (is2_2 ? a_x2 : a_x1);

//------------ group 3 ------------
wire is2_3 = (sel3 == 3'b011) | (sel3 == 3'b100);
wire is0_3 = (sel3 == 3'b000) | (sel3 == 3'b111);
wire neg3  = (sel3 == 3'b100) | (sel3 == 3'b101) | (sel3 == 3'b110);
wire [13:0] mag3 = {14{~is0_3}} & (is2_3 ? a_x2 : a_x1);

//------------ group 4 ------------
wire is2_4 = (sel4 == 3'b011) | (sel4 == 3'b100);
wire is0_4 = (sel4 == 3'b000) | (sel4 == 3'b111);
wire neg4  = (sel4 == 3'b100) | (sel4 == 3'b101) | (sel4 == 3'b110);
wire [13:0] mag4 = {14{~is0_4}} & (is2_4 ? a_x2 : a_x1);

//------------ group 5 ------------
wire is2_5 = (sel5 == 3'b011) | (sel5 == 3'b100);
wire is0_5 = (sel5 == 3'b000) | (sel5 == 3'b111);
wire neg5  = (sel5 == 3'b100) | (sel5 == 3'b101) | (sel5 == 3'b110);
wire [13:0] mag5 = {14{~is0_5}} & (is2_5 ? a_x2 : a_x1);

//------------ group 6 ------------
wire is2_6 = (sel6 == 3'b011) | (sel6 == 3'b100);
wire is0_6 = (sel6 == 3'b000) | (sel6 == 3'b111);
wire neg6  = (sel6 == 3'b100) | (sel6 == 3'b101) | (sel6 == 3'b110);
wire [13:0] mag6 = {14{~is0_6}} & (is2_6 ? a_x2 : a_x1);

//--- 7 partial products, 24b two's complement (mod 2^24) ---
// Sign-truncated: only ~neg kept at MSB of each PP window; upper bits tied to 1'b0.
// Constant 24'hAAC000 in neg_c compensates the omitted sign extension
// (= 2^24 - (2^14 + 2^16 + 2^18 + 2^20 + 2^22)).
wire [24-1:0] pp_0 = { {9{1'b0}}, ~neg0, (neg0 ? ~mag0 : mag0)                          };
wire [24-1:0] pp_1 = { {7{1'b0}}, ~neg1, (neg1 ? ~mag1 : mag1),  1'b0, neg0             };
wire [24-1:0] pp_2 = { {5{1'b0}}, ~neg2, (neg2 ? ~mag2 : mag2),  1'b0, neg1, 2'd0        };
wire [24-1:0] pp_3 = { {3{1'b0}}, ~neg3, (neg3 ? ~mag3 : mag3),  1'b0, neg2, 4'd0        };
wire [24-1:0] pp_4 = { {1{1'b0}}, ~neg4, (neg4 ? ~mag4 : mag4),  1'b0, neg3, 6'd0        };
wire [24-1:0] pp_5 = {                   (neg5 ? ~mag5 : mag5),  1'b0, neg4, 8'd0        };
wire [24-1:0] pp_6 = {                   (neg6 ? ~mag6[11:0] : mag6[11:0]),
                                         1'b0, neg5, 10'd0                              };

// neg_c: only neg6 remains (no PP_7 to fold into); + sign-truncation constant
wire [24-1:0] neg_c = 24'hAAC000 | {11'd0, neg6, 12'd0};

// 8 tree inputs = 7 PP + 1 correction constant
wire [8*24-1:0] op_w24 = {neg_c, pp_6, pp_5, pp_4, pp_3, pp_2, pp_1, pp_0};

//============== 8:2 compression tree + r1 ==============
wire [24-1:0] add_res0, add_res1;
DW02_tree #(8,24) u0_add_tree (.INPUT(op_w24), .OUT0(add_res0), .OUT1(add_res1));

wire [24-1:0] add_res0_r1, add_res1_r1;
pipe_r1 #(48) u0_add_pipe (.clk(clk), .rst_n(rst_n), .en(i_op_en),
    .din({add_res1,add_res0}), .dout({add_res1_r1,add_res0_r1}));

//================== 24-bit CPA ==================
wire [23:0] add_res_r1 = add_res0_r1 + add_res1_r1;
assign o_res = add_res_r1;

endmodule
