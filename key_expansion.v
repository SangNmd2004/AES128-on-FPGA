`timescale 1ns / 1ps

module key_expansion (
    input  wire [127:0] key_in,
    input  wire [3:0]   round_idx,
    output reg  [127:0] round_key_out
);
    wire [31:0] w [0:43]; // 44 word (m?i word 32-bit) cho 11 kh�a
    wire [31:0] rcon [1:10];

    // C�c h?ng s? Rcon cho 10 v�ng
    assign rcon[1] = 32'h01000000; assign rcon[2] = 32'h02000000;
    assign rcon[3] = 32'h04000000; assign rcon[4] = 32'h08000000;
    assign rcon[5] = 32'h10000000; assign rcon[6] = 32'h20000000;
    assign rcon[7] = 32'h40000000; assign rcon[8] = 32'h80000000;
    assign rcon[9] = 32'h1b000000; assign rcon[10]= 32'h36000000;

    // Kh�a ban ??u (Round 0)
    assign w[0] = key_in[127:96];
    assign w[1] = key_in[95:64];
    assign w[2] = key_in[63:32];
    assign w[3] = key_in[31:0];

    // H�m SubWord s? d?ng module sbox ?� c�
    genvar i;
    generate
        for (i = 4; i < 44; i = i + 1) begin : key_gen
            if (i % 4 == 0) begin
                wire [7:0] s0, s1, s2, s3;
                // RotWord v� SubWord (d?ch v�ng w[i-1] sang tr�i 1 byte r?i ??a qua S-Box)
                sbox u0(.in_byte(w[i-1][23:16]), .out_byte(s0));
                sbox u1(.in_byte(w[i-1][15:8]),  .out_byte(s1));
                sbox u2(.in_byte(w[i-1][7:0]),   .out_byte(s2));
                sbox u3(.in_byte(w[i-1][31:24]), .out_byte(s3));
                
                assign w[i] = w[i-4] ^ {s0, s1, s2, s3} ^ rcon[i/4];
            end else begin
                assign w[i] = w[i-4] ^ w[i-1];
            end
        end
    endgenerate

    // Ch?n kh�a ??u ra d?a tr�n round_idx
    always @(*) begin
        case(round_idx)
            4'd0:  round_key_out = {w[0], w[1], w[2], w[3]};
            4'd1:  round_key_out = {w[4], w[5], w[6], w[7]};
            4'd2:  round_key_out = {w[8], w[9], w[10], w[11]};
            4'd3:  round_key_out = {w[12], w[13], w[14], w[15]};
            4'd4:  round_key_out = {w[16], w[17], w[18], w[19]};
            4'd5:  round_key_out = {w[20], w[21], w[22], w[23]};
            4'd6:  round_key_out = {w[24], w[25], w[26], w[27]};
            4'd7:  round_key_out = {w[28], w[29], w[30], w[31]};
            4'd8:  round_key_out = {w[32], w[33], w[34], w[35]};
            4'd9:  round_key_out = {w[36], w[37], w[38], w[39]};
            4'd10: round_key_out = {w[40], w[41], w[42], w[43]};
            default: round_key_out = 128'd0;
        endcase
    end
endmodule