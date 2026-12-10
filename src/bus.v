    `default_nettype none
    module bus (
        input clk, input rstn,
        input [15:0] c_addr, input c_rdr, input c_wdr, input [7:0] c_wd, output [7:0] c_rd,
        input [7:0] s_rd, output reg [9:0] s_addr, output reg s_we, output reg s_ena, output reg [7:0] s_wd,
        input u_txr, input u_rxr, input [7:0] u_rxd, output reg u_txs, output reg [7:0] u_txd, output reg u_rxack,
        input [7:0] g_rd, output reg g_we, output reg [3:0] g_addr, output reg [7:0] g_wd,
        input [7:0] t_rd, output reg t_we, output reg [3:0] t_addr, output reg [7:0] t_wd,
        input [7:0] i_rd, output reg i_we, output reg [3:0] i_addr, output reg [7:0] i_wd,
        input [7:0] spi_rd, output reg spi_we, output reg [3:0] spi_addr, output reg [7:0] spi_wd 
    );

        reg ex_s;
        reg [7:0] mmio_rd;
        always @(*) begin
            s_ena = 1'b0;
            s_we = 1'b0;
            u_txs = 1'b0;
            u_rxack = 1'b0;
            g_we = 1'b0;
            s_addr = 10'b0;
            s_wd = 8'b0;
            u_txd = 8'b0;
            g_addr = 4'b0; 
            g_wd  = 8'b0;
            t_we = 1'b0;
            t_addr = 4'b0; 
            t_wd  = 8'b0;
            i_we = 1'b0;
            i_addr = 4'b0; 
            i_wd  = 8'b0;
            spi_we = 1'b0;
            spi_addr = 4'b0; 
            spi_wd  = 8'b0;

            if (c_addr[15:10] == 6'd0) begin
                s_ena = c_rdr | c_wdr;
                s_we = c_wdr;
                s_addr = c_addr[9:0];
                s_wd = c_wd;
            end
            if (c_addr[15:8] == 8'hFF) begin
                casez (c_addr[7:0])
                    8'h00 : begin
                        u_txd = c_wd;
                        u_txs = c_wdr;
                        u_rxack = c_rdr;
                    end
                    8'h02 , 8'h03 , 8'h04 , 8'h05 , 8'h06 , 8'h07 , 8'h08 : begin
                        g_addr = c_addr[3:0];
                        g_wd = c_wd;
                        g_we = c_wdr;
                    end
                    8'h1? : begin
                        t_addr = c_addr[3:0];
                        t_wd = c_wd;
                        t_we = c_wdr;
                    end
                    8'h2? : begin
                        i_addr = c_addr[3:0];
                        i_wd = c_wd;
                        i_we = c_wdr;
                    end
                    8'h3? : begin
                        spi_addr = c_addr[3:0];
                        spi_wd = c_wd;
                        spi_we = c_wdr;
                    end
                    default : ;
                endcase
            end
        end

        always @(posedge clk) begin
            if (~rstn) begin
                ex_s <= 1'b0;
                mmio_rd <= 8'b0;
            end
            else begin
                ex_s <= (c_addr[15:10] == 6'd0);
                casez (c_addr)
                    16'hFF00 : mmio_rd <= u_rxd;
                    16'hFF01 : mmio_rd <= {6'b0, u_txr, u_rxr};
                    16'hFF02 , 16'hFF03 , 16'hFF04 , 16'hFF05 , 16'hFF06 , 16'hFF07 , 16'hFF08 : mmio_rd <= g_rd;
                    16'hFF1? : mmio_rd <= t_rd;
                    16'hFF2? : mmio_rd <= i_rd;
                    16'hFF3? : mmio_rd <= spi_rd;
                    default : mmio_rd <= 8'h00;
                endcase
            end
        end

        assign c_rd = ex_s ? s_rd : mmio_rd;
    endmodule
    `default_nettype wire
