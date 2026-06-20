`timescale 1ns / 1ps

module uart_rx #(
    parameter CLK_FREQ = 50000000,
    parameter BAUD_RATE = 115200
)(
    input wire clk,
    input wire rst_n,
    input wire rx,
    output reg [7:0] data_out,
    output reg data_valid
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
    reg [7:0] rx_data;
    reg rx_r, rx_rr; // Synchronizers

    // Synchronize RX to avoid metastability
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_r  <= 1'b1;
            rx_rr <= 1'b1;
        end else begin
            rx_r  <= rx;
            rx_rr <= rx_r;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            clk_count <= 0;
            bit_idx <= 0;
            data_out <= 0;
            data_valid <= 0;
            rx_data <= 0;
        end else begin
            case (state)
                IDLE: begin
                    data_valid <= 0;
                    clk_count <= 0;
                    bit_idx <= 0;
                    if (rx_rr == 1'b0) begin // Start bit detected
                        state <= START;
                    end
                end
                
                START: begin
                    if (clk_count == (CLKS_PER_BIT-1)/2) begin // Sample at middle
                        if (rx_rr == 1'b0) begin
                            clk_count <= 0;
                            state <= DATA;
                        end else begin
                            state <= IDLE; // False alarm
                        end
                    end else begin
                        clk_count <= clk_count + 16'd1;
                    end
                end
                
                DATA: begin
                    if (clk_count < CLKS_PER_BIT-1) begin
                        clk_count <= clk_count + 16'd1;
                    end else begin
                        clk_count <= 0;
                        rx_data[bit_idx] <= rx_rr;
                        
                        if (bit_idx < 7) begin
                            bit_idx <= bit_idx + 3'd1;
                        end else begin
                            bit_idx <= 0;
                            state <= STOP;
                        end
                    end
                end
                
                STOP: begin
                    if (clk_count < CLKS_PER_BIT-1) begin
                        clk_count <= clk_count + 16'd1;
                    end else begin
                        data_out <= rx_data;
                        data_valid <= 1'b1;
                        state <= CLEAN;
                    end
                end
                
                CLEAN: begin
                    data_valid <= 0;
                    state <= IDLE;
                end
                
                default: state <= IDLE;
            endcase
        end
    end

endmodule
