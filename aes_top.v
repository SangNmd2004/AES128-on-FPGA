`timescale 1ns / 1ps

module aes_top (
    input  wire clk,
    input  wire rst_n,          // Active-low reset
    input  wire start,          // T�n hi?u b?t ??u m� h�a
    input  wire [127:0] plaintext,
    input  wire [127:0] key,
    output reg  [127:0] ciphertext,
    output reg  done
);
    // Khai b�o c�c tr?ng th�i c?a FSM
    localparam IDLE  = 2'b00;
    localparam ROUND = 2'b01;
    localparam FINAL = 2'b10;
    localparam DONE  = 2'b11;

    reg [1:0] state, next_state;
    reg [3:0] round_idx;
    reg [127:0] current_state_reg;

    // C�c t�n hi?u k?t n?i n?i b?
    wire [127:0] sub_out, shift_out, mix_out, add_out;
    wire [127:0] round_key_current;
    
    // Gi? l?p module Key Expansion xu?t ra kh�a theo index
    key_expansion u_key_exp (
        .key_in(key),
        .round_idx(round_idx),
        .round_key_out(round_key_current)
    );

    // Gh�p n?i c�c kh?i Datapath
    subbytes    u_sub   (.state_in(current_state_reg), .state_out(sub_out));
    shiftrows   u_shift (.state_in(sub_out), .state_out(shift_out));
    mixcolumns  u_mix   (.state_in(shift_out), .state_out(mix_out));
    
    // Mux ch?n ??u v�o cho AddRoundKey
    wire [127:0] add_in = (state == FINAL) ? shift_out : mix_out;
    addroundkey u_add   (.state_in(add_in), .round_key(round_key_current), .state_out(add_out));

    // Kh?i 1: FSM - Chuy?n tr?ng th�i
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            round_idx <= 0;
        end else begin
            case (state)
                IDLE: begin
                    if (start) begin
                        state <= ROUND;
                        round_idx <= 1;
                    end
                end
                ROUND: begin
                    if (round_idx == 9)
                        state <= FINAL;
                    round_idx <= round_idx + 4'd1;
                end
                FINAL: begin
                    state <= DONE;
                end
                DONE: begin
                    // ??I CPU X�A L?NH START R?I M?I V? IDLE
                    if (!start) begin 
                        state <= IDLE;
                    end
                end
            endcase
        end
    end

    // Kh?i 2: Datapath - C?p nh?t d? li?u
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            current_state_reg <= 128'd0;
            ciphertext <= 128'd0;
            done <= 1'b0;
        end else begin
            case (state)
                IDLE: begin
                    done <= 1'b0; // T?t c? done khi ?� v? IDLE
                    if (start) begin
                        current_state_reg <= plaintext ^ key; 
                    end
                end
                ROUND, FINAL: begin
                    current_state_reg <= add_out;
                end
                DONE: begin
                    done <= 1'b1; // Gi? c? done m?c 1 ?? CPU k?p ??c
                    ciphertext <= current_state_reg;
                end
            endcase
        end
    end
endmodule