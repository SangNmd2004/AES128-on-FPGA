`timescale 1ns / 1ps

module uart_tx #(
    parameter CLK_FREQ = 50000000,
    parameter BAUD_RATE = 115200
)(
    input wire clk,
    input wire rst_n,
    input wire [7:0] data_in,
    input wire data_valid,
    output reg tx,
    output reg tx_active,
    output reg tx_done
);

    localparam CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;
    
    localparam IDLE  = 3'd0,
               START = 3'd1,
               DATA  = 3'd2,
               STOP  = 3'd3,
               CLEAN = 3'd4;
               
    reg [2:0] state;
    reg [15:0] clk_count;
    reg [2:0] bit_idx;
    reg [7:0] tx_data;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            tx <= 1'b1;
            tx_active <= 0;
            tx_done <= 0;
            clk_count <= 0;
            bit_idx <= 0;
            tx_data <= 0;
        end else begin
            case (state)
                IDLE: begin
                    tx <= 1'b1;
                    tx_done <= 0;
                    clk_count <= 0;
                    bit_idx <= 0;
                    
                    if (data_valid) begin
                        tx_active <= 1'b1;
                        tx_data <= data_in;
                        state <= START;
                    end else begin
                        tx_active <= 0;
                    end
                end
                
                START: begin
                    tx <= 1'b0; // Start bit
                    if (clk_count < CLKS_PER_BIT-1) begin
                        clk_count <= clk_count + 16'd1;
                    end else begin
                        clk_count <= 0;
                        state <= DATA;
                    end
                end
                
                DATA: begin
                    tx <= tx_data[bit_idx];
                    if (clk_count < CLKS_PER_BIT-1) begin
                        clk_count <= clk_count + 16'd1;
                    end else begin
                        clk_count <= 0;
                        if (bit_idx < 7) begin
                            bit_idx <= bit_idx + 3'd1;
                        end else begin
                            bit_idx <= 0;
                            state <= STOP;
                        end
                    end
                end
                
                STOP: begin
                    tx <= 1'b1; // Stop bit
                    if (clk_count < CLKS_PER_BIT-1) begin
                        clk_count <= clk_count + 16'd1;
                    end else begin
                        tx_done <= 1'b1;
                        tx_active <= 0;
                        state <= CLEAN;
                    end
                end
                
                CLEAN: begin
                    tx_done <= 0;
                    state <= IDLE;
                end
                
                default: state <= IDLE;
            endcase
        end
    end

endmodule
