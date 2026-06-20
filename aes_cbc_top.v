`timescale 1ns / 1ps

module aes_cbc_top (
    input  wire clk,
    input  wire rst_n,
    input  wire start,
    input  wire chain_reset, // Tín hiệu reset riêng để quay lại dùng IV ban đầu
    input  wire [127:0] plaintext,
    input  wire [127:0] key,
    input  wire [127:0] iv,
    output wire [127:0] ciphertext,
    output wire done
);

    reg [127:0] prev_ciphertext;
    wire [127:0] aes_in;

    // Trong chế độ CBC: Đầu vào của AES = Bản rõ XOR Bản mã trước đó
    assign aes_in = plaintext ^ prev_ciphertext;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            prev_ciphertext <= iv;
        end else if (chain_reset) begin
            prev_ciphertext <= iv;
        end else if (done) begin
            // Lưu lại bản mã vừa tạo ra để dùng cho vòng lặp tiếp theo
            prev_ciphertext <= ciphertext;
        end
    end

    // Tái sử dụng lõi ECB cũ để mã hóa
    aes_top u_aes_ecb (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .plaintext(aes_in),
        .key(key),
        .ciphertext(ciphertext),
        .done(done)
    );

endmodule
