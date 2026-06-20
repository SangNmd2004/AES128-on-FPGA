`timescale 1ns / 1ps

module de1_uart_aes_top (
    input  wire CLOCK_50,
    input  wire [3:0] KEY, // KEY[0] is reset
    input  wire [2:0] SW,  // Cổng công tắc chọn chế độ
    input  wire UART_RXD,
    output wire UART_TXD,
    output wire [9:0] LEDR,
    output wire [7:0] LEDG,
    output wire [6:0] HEX0,
    output wire [6:0] HEX1,
    output wire [6:0] HEX2,
    output wire [6:0] HEX3
);

    wire clk = CLOCK_50;
    wire rst_n = KEY[0];
    
    // ==========================================
    // HARDCODED AES KEY (128-bit)
    // ==========================================
    localparam [127:0] AES_KEY = 128'h2b7e151628aed2a6abf7158809cf4f3c;

    // ==========================================
    // UART RX
    // ==========================================
    wire [7:0] rx_data;
    wire rx_valid;
    
    uart_rx #(.CLK_FREQ(50000000), .BAUD_RATE(115200)) u_rx (
        .clk(clk),
        .rst_n(rst_n),
        .rx(UART_RXD),
        .data_out(rx_data),
        .data_valid(rx_valid)
    );

    // ==========================================
    // UART TX
    // ==========================================
    reg  [7:0] tx_data;
    reg  tx_valid;
    wire tx_active;
    wire tx_done;
    
    uart_tx #(.CLK_FREQ(50000000), .BAUD_RATE(115200)) u_tx (
        .clk(clk),
        .rst_n(rst_n),
        .data_in(tx_data),
        .data_valid(tx_valid),
        .tx(UART_TXD),
        .tx_active(tx_active),
        .tx_done(tx_done)
    );

    // ==========================================
    // AES CORE (MUX)
    // ==========================================
    reg aes_start;
    reg chain_reset;
    reg [127:0] aes_plaintext;
    wire [127:0] aes_ciphertext_ecb;
    wire [127:0] aes_ciphertext_cbc;
    wire [127:0] aes_ciphertext_gcm;
    wire [127:0] aes_auth_tag_gcm;
    wire aes_done_ecb;
    wire aes_done_cbc;
    wire aes_done_gcm;
    wire aes_ready_gcm;

    localparam [95:0] GCM_IV = 96'h9313225df88406e555909c5aff5269aa;

    aes_top u_aes_ecb (
        .clk(clk),
        .rst_n(rst_n),
        .start(aes_start && (current_mode == 2'd1)),
        .plaintext(aes_plaintext),
        .key(AES_KEY),
        .ciphertext(aes_ciphertext_ecb),
        .done(aes_done_ecb)
    );

    aes_cbc_top u_aes_cbc (
        .clk(clk),
        .rst_n(rst_n),
        .start(aes_start && (current_mode == 2'd2)),
        .chain_reset(chain_reset),
        .plaintext(aes_plaintext),
        .key(AES_KEY),
        .iv({GCM_IV, 32'd0}),
        .ciphertext(aes_ciphertext_cbc),
        .done(aes_done_cbc)
    );

    aes_gcm_top u_aes_gcm (
        .clk(clk),
        .rst_n(rst_n),
        .start(aes_start && (current_mode == 2'd3)),
        .chain_reset(chain_reset),
        .plaintext(aes_plaintext),
        .key(AES_KEY),
        .iv(GCM_IV),
        .ciphertext(aes_ciphertext_gcm),
        .auth_tag(aes_auth_tag_gcm),
        .done(aes_done_gcm),
        .ready(aes_ready_gcm)
    );

    wire [127:0] aes_ciphertext = (current_mode == 2'd1) ? aes_ciphertext_ecb :
                                  (current_mode == 2'd2) ? aes_ciphertext_cbc :
                                  aes_ciphertext_gcm;

    wire aes_done = (current_mode == 2'd1) ? aes_done_ecb :
                    (current_mode == 2'd2) ? aes_done_cbc :
                    aes_done_gcm;

    // ==========================================
    // MAIN FSM
    // ==========================================
    localparam S_IDLE      = 3'd0;
    localparam S_RX_GATHER = 3'd1;
    localparam S_AES_RUN   = 3'd2;
    localparam S_TX_SEND   = 3'd3;
    localparam S_TX_WAIT   = 3'd4;
    localparam S_TX_DELAY  = 3'd5;
    localparam S_WAIT_MODE = 3'd6;
    
    reg [2:0] state;
    reg [5:0] byte_cnt; // Đổi thành 6-bit để chứa tới 33 bytes
    reg [263:0] tx_buffer; // Đổi thành 264 bit (33 bytes) để chứa Header + Data
    reg [26:0] delay_cnt;
    reg [1:0] current_mode;
    reg [2:0] prev_SW;
    
    // Status LEDs
    assign LEDG[0] = (state == S_IDLE);
    assign LEDG[7:1] = 7'b0;
    assign LEDR[0] = (state == S_RX_GATHER);
    assign LEDR[1] = (state == S_AES_RUN);
    assign LEDR[2] = (state == S_TX_SEND || state == S_TX_WAIT || state == S_TX_DELAY);
    assign LEDR[9:3] = 7'b0;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_WAIT_MODE; // Khởi động vào trạng thái chờ cấu hình
            aes_plaintext <= 128'd0;
            aes_start <= 1'b0;
            chain_reset <= 1'b0;
            tx_data <= 8'd0;
            tx_valid <= 1'b0;
            byte_cnt <= 6'd0;
            tx_buffer <= 256'd0;
            delay_cnt <= 27'd0;
            current_mode <= 2'd0;
            prev_SW <= 3'b000;
        end else begin
            prev_SW <= SW;
            
            // Nếu có bất kỳ sự thay đổi công tắc nào (kể cả khi đang nhận/gửi dữ liệu)
            // Ép FSM quay về trạng thái S_WAIT_MODE ngay lập tức để chống kẹt state.
            if (SW != prev_SW) begin
                state <= S_WAIT_MODE;
                aes_start <= 1'b0;
                tx_valid <= 1'b0;
                byte_cnt <= 6'd0;
                tx_buffer <= 264'd0;
                delay_cnt <= 27'd0;
            end else case (state)
                S_WAIT_MODE: begin
                    chain_reset <= 1; // Bật reset cho CBC và GCM khi đổi chế độ
                    if (SW == 3'b001) begin
                        current_mode <= 2'd1; // ECB
                        state <= S_IDLE;
                    end else if (SW == 3'b010) begin
                        current_mode <= 2'd2; // CBC
                        state <= S_IDLE;
                    end else if (SW == 3'b100) begin
                        current_mode <= 2'd3; // GCM
                        state <= S_IDLE;
                    end else begin
                        if (rx_valid) begin
                            // Nếu đang báo lỗi mạch (sai công tắc) mà nhận được dữ liệu UART
                            // Trả về cờ lỗi 0xEE (1 byte)
                            tx_buffer <= {8'hEE, 256'd0};
                            byte_cnt <= 6'd1;
                            state <= S_TX_SEND;
                        end else begin
                            state <= S_WAIT_MODE;
                        end
                    end
                end

                S_IDLE: begin
                    if (SW != 3'b001 && SW != 3'b010 && SW != 3'b100) begin
                        state <= S_WAIT_MODE; // Báo lỗi nếu gạt sai khi đang ở IDLE
                    end else if (current_mode == 2'd3 && !aes_ready_gcm) begin
                        // Wait for GCM to compute H and Y0
                        chain_reset <= 0;
                    end else begin
                        chain_reset <= 0;
                        aes_start <= 1'b0;
                        byte_cnt <= 6'd0;
                        if (rx_valid) begin
                            aes_plaintext <= {aes_plaintext[119:0], rx_data};
                            byte_cnt <= 6'd1;
                            state <= S_RX_GATHER;
                        end
                    end
                end
                
                S_RX_GATHER: begin
                    if (rx_valid) begin
                        aes_plaintext <= {aes_plaintext[119:0], rx_data};
                        if (byte_cnt == 6'd15) begin
                            byte_cnt <= 0;
                            aes_start <= 1'b1;
                            state <= S_AES_RUN;
                        end else begin
                            byte_cnt <= byte_cnt + 6'd1;
                        end
                    end
                end
                
                S_AES_RUN: begin
                    aes_start <= 1'b0; // Pulse for 1 cycle
                    if (aes_done) begin
                        if (current_mode == 2'd3) begin
                            // GCM: Header(1) + Cipher(16) + Tag(16) = 33 bytes
                            tx_buffer <= {8'd3, aes_ciphertext, aes_auth_tag_gcm};
                            byte_cnt <= 6'd33;
                        end else begin
                            // ECB/CBC: Header(1) + Cipher(16) = 17 bytes
                            tx_buffer <= { {6'b0, current_mode}, aes_ciphertext, 128'd0};
                            byte_cnt <= 6'd17;
                        end
                        state <= S_TX_SEND;
                    end
                end
                
                S_TX_SEND: begin
                    if (byte_cnt > 0) begin
                        // byte_cnt = 33, 17 (Header) -> Gửi ngay không đợi
                        // byte_cnt lẻ (31, 29, 15...) -> Gửi ngay không đợi (nửa sau của 2 bytes hiển thị)
                        // byte_cnt chẵn (32, 30, 16...) -> Chờ 2s để hiển thị trên LED 7 đoạn
                        if (byte_cnt == 6'd33 || byte_cnt == 6'd17 || byte_cnt[0] == 1'b1) begin
                            tx_data <= tx_buffer[263:256];
                            tx_valid <= 1'b1;
                            state <= S_TX_WAIT;
                        end else begin
                            delay_cnt <= 27'd0;
                            state <= S_TX_DELAY;
                        end
                    end else begin
                        state <= S_IDLE;
                    end
                end
                
                S_TX_DELAY: begin
                    if (delay_cnt == 27'd100_000_000) begin
                        tx_data <= tx_buffer[263:256];
                        tx_valid <= 1'b1;
                        state <= S_TX_WAIT;
                    end else begin
                        delay_cnt <= delay_cnt + 27'd1;
                    end
                end
                
                S_TX_WAIT: begin
                    tx_valid <= 1'b0;
                    if (tx_done) begin
                        tx_buffer <= {tx_buffer[255:0], 8'h00};
                        byte_cnt <= byte_cnt - 6'd1;
                        state <= S_TX_SEND;
                    end
                end
                
                default: state <= S_IDLE;
            endcase
        end
    end

    // ==========================================
    // 7-SEGMENT HEX DISPLAYS
    // Sau khi byte Header gửi đi nhanh chóng, phần Data sẽ trượt vào bit 263
    // ==========================================
    wire [6:0] h3_seg, h2_seg, h1_seg, h0_seg;
    hex_decoder h3(.hex_digit(tx_buffer[263:260]), .seg(h3_seg));
    hex_decoder h2(.hex_digit(tx_buffer[259:256]), .seg(h2_seg));
    hex_decoder h1(.hex_digit(tx_buffer[255:252]), .seg(h1_seg));
    hex_decoder h0(.hex_digit(tx_buffer[251:248]), .seg(h0_seg));

    // Hiển thị '----' (mã 7'b0111111) nếu lỗi chọn chế độ
    assign HEX3 = (state == S_WAIT_MODE) ? 7'b0111111 : h3_seg;
    assign HEX2 = (state == S_WAIT_MODE) ? 7'b0111111 : h2_seg;
    assign HEX1 = (state == S_WAIT_MODE) ? 7'b0111111 : h1_seg;
    assign HEX0 = (state == S_WAIT_MODE) ? 7'b0111111 : h0_seg;

endmodule

// ==========================================
// HEX DECODER MODULE (Active Low for DE1)
// ==========================================
module hex_decoder (
    input  wire [3:0] hex_digit,
    output reg  [6:0] seg
);
    always @(*) begin
        case (hex_digit)
            4'h0: seg = 7'b1000000;
            4'h1: seg = 7'b1111001;
            4'h2: seg = 7'b0100100;
            4'h3: seg = 7'b0110000;
            4'h4: seg = 7'b0011001;
            4'h5: seg = 7'b0010010;
            4'h6: seg = 7'b0000010;
            4'h7: seg = 7'b1111000;
            4'h8: seg = 7'b0000000;
            4'h9: seg = 7'b0010000;
            4'ha: seg = 7'b0001000;
            4'hb: seg = 7'b0000011;
            4'hc: seg = 7'b1000110;
            4'hd: seg = 7'b0100001;
            4'he: seg = 7'b0000110;
            4'hf: seg = 7'b0001110;
            default: seg = 7'b1111111;
        endcase
    end
endmodule
