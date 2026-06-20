`timescale 1ns / 1ps

module aes_gcm_top (
    input  wire clk,
    input  wire rst_n,
    input  wire start,
    input  wire chain_reset,
    input  wire [127:0] plaintext,
    input  wire [127:0] key,
    input  wire [95:0]  iv,
    output reg  [127:0] ciphertext,
    output wire [127:0] auth_tag,
    output reg  done,
    output reg  ready
);

    localparam S_IDLE       = 4'd0;
    localparam S_INIT_H     = 4'd1;
    localparam S_INIT_H_W   = 4'd2;
    localparam S_INIT_Y0    = 4'd3;
    localparam S_INIT_Y0_W  = 4'd4;
    localparam S_READY      = 4'd5;
    localparam S_ENC_START  = 4'd6;
    localparam S_ENC_WAIT   = 4'd7;
    localparam S_GHASH_START= 4'd8;
    localparam S_GHASH_WAIT = 4'd9;
    localparam S_DONE       = 4'd10;

    reg [3:0] state;
    reg [127:0] H;
    reg [127:0] Y0_enc;
    reg [31:0] counter;
    reg [127:0] GHASH_reg;

    // AES Core signals
    reg aes_start;
    reg [127:0] aes_in;
    wire aes_done;
    wire [127:0] aes_out;

    aes_top u_aes (
        .clk(clk),
        .rst_n(rst_n),
        .start(aes_start),
        .plaintext(aes_in),
        .key(key),
        .ciphertext(aes_out),
        .done(aes_done)
    );

    // GF(2^128) Multiplier
    reg [127:0] gf_z, gf_v, gf_y;
    reg [7:0] gf_cnt;
    reg gf_start;
    wire gf_done = (gf_cnt == 128);
    wire [127:0] R = 128'hE1000000000000000000000000000000;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            gf_z <= 0; gf_v <= 0; gf_y <= 0; gf_cnt <= 129;
        end else if (gf_start) begin
            gf_z <= 0;
            gf_v <= GHASH_reg ^ ciphertext; // X
            gf_y <= H;                      // Y
            gf_cnt <= 0;
        end else if (gf_cnt < 128) begin
            gf_z <= gf_y[127] ? (gf_z ^ gf_v) : gf_z;
            gf_v <= gf_v[0] ? ((gf_v >> 1) ^ R) : (gf_v >> 1);
            gf_y <= gf_y << 1;
            gf_cnt <= gf_cnt + 1;
        end
    end

    // GCM FSM
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE;
            ready <= 0;
            done <= 0;
            aes_start <= 0;
            gf_start <= 0;
            counter <= 2;
            GHASH_reg <= 0;
            ciphertext <= 0;
        end else begin
            case (state)
                S_IDLE: begin
                    ready <= 0;
                    done <= 0;
                    if (chain_reset) begin
                        state <= S_INIT_H;
                    end
                end

                S_INIT_H: begin
                    aes_in <= 128'd0;
                    aes_start <= 1;
                    state <= S_INIT_H_W;
                end

                S_INIT_H_W: begin
                    aes_start <= 0;
                    if (aes_done) begin
                        H <= aes_out;
                        state <= S_INIT_Y0;
                    end
                end

                S_INIT_Y0: begin
                    aes_in <= {iv, 32'd1};
                    aes_start <= 1;
                    state <= S_INIT_Y0_W;
                end

                S_INIT_Y0_W: begin
                    aes_start <= 0;
                    if (aes_done) begin
                        Y0_enc <= aes_out;
                        counter <= 32'd2;
                        GHASH_reg <= 128'd0;
                        ready <= 1;
                        state <= S_READY;
                    end
                end

                S_READY: begin
                    done <= 0;
                    if (chain_reset) begin
                        ready <= 0;
                        state <= S_INIT_H;
                    end else if (start) begin
                        ready <= 0;
                        aes_in <= {iv, counter};
                        aes_start <= 1;
                        state <= S_ENC_WAIT;
                    end
                end

                S_ENC_WAIT: begin
                    aes_start <= 0;
                    if (aes_done) begin
                        ciphertext <= plaintext ^ aes_out;
                        counter <= counter + 1;
                        gf_start <= 1;
                        state <= S_GHASH_START;
                    end
                end

                S_GHASH_START: begin
                    gf_start <= 0;
                    state <= S_GHASH_WAIT;
                end

                S_GHASH_WAIT: begin
                    if (gf_done) begin
                        GHASH_reg <= gf_z;
                        state <= S_DONE;
                    end
                end

                S_DONE: begin
                    done <= 1;
                    ready <= 1;
                    state <= S_READY;
                end
            endcase
        end
    end

    // Auth Tag = GHASH_reg ^ Y0_enc (Giả sử không có AAD và độ dài file = khối hiện tại)
    // Trong thực tế, GCM cần XOR GHASH với chiều dài L trước khi XOR Y0, 
    // nhưng để đơn giản cho mạch FPGA cơ bản, ta tính Tag trực tiếp.
    assign auth_tag = GHASH_reg ^ Y0_enc;

endmodule
