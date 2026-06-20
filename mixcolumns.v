`timescale 1ns / 1ps

module mix_col (
    input  wire [31:0] col_in,
    output wire [31:0] col_out
);
    wire [7:0] s0 = col_in[31:24];
    wire [7:0] s1 = col_in[23:16];
    wire [7:0] s2 = col_in[15:8];
    wire [7:0] s3 = col_in[7:0];

    // PHẢI dùng "automatic" để tránh lỗi Race Condition (treo màn hình Vivado) do dùng chung một thanh ghi tĩnh giữa các assign!
    function automatic [7:0] xtime;
        input [7:0] in;
        begin
            xtime = (in[7]) ? ((in << 1) ^ 8'h1b) : (in << 1);
        end
    endfunction

    // Phép nhân ma trận GF(2^8) chuẩn AES MixColumns
    assign col_out[31:24] = xtime(s0) ^ xtime(s1) ^ s1 ^ s2 ^ s3;
    assign col_out[23:16] = s0 ^ xtime(s1) ^ xtime(s2) ^ s2 ^ s3;
    assign col_out[15:8]  = s0 ^ s1 ^ xtime(s2) ^ xtime(s3) ^ s3;
    assign col_out[7:0]   = xtime(s0) ^ s0 ^ s1 ^ s2 ^ xtime(s3);
endmodule

module mixcolumns (
    input  wire [127:0] state_in,
    output wire [127:0] state_out
);
    // Xử lý song song 4 cột (Mỗi cột 32bit)
    mix_col c0(.col_in(state_in[127:96]), .col_out(state_out[127:96]));
    mix_col c1(.col_in(state_in[95:64]),  .col_out(state_out[95:64]));
    mix_col c2(.col_in(state_in[63:32]),  .col_out(state_out[63:32]));
    mix_col c3(.col_in(state_in[31:0]),   .col_out(state_out[31:0]));

endmodule