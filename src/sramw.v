`default_nettype none
module sramw ( 
    input  wire       clk, 
    input  wire       ena, 
    input  wire       we, 
    input  wire [9:0] addr, 
    input  wire [7:0] wd, 
    output wire [7:0] rd
);

`ifdef USE_GF180_SRAM
    wire [7:0] rd0, rd1;
    reg addr9 = 1'b0;
    always @(posedge clk)
        addr9 <= ena ? addr[9] : addr9;

    wire       cen0_raw = ~(ena & ~addr[9]);
    wire       cen1_raw = ~(ena &  addr[9]);
    wire       gwen_raw = ~we;

`ifndef SYNTHESIS
    wire       cen0, cen1, gwen;
    wire [8:0] a_mac;
    wire [7:0] d_mac;
    assign #12 cen0  = cen0_raw;
    assign #12 cen1  = cen1_raw;
    assign #12 gwen  = gwen_raw;
    assign #12 a_mac = addr[8:0];
    assign #12 d_mac = wd;
`else
    wire       cen0  = cen0_raw;
    wire       cen1  = cen1_raw;
    wire       gwen  = gwen_raw;
    wire [8:0] a_mac = addr[8:0];
    wire [7:0] d_mac = wd;
`endif

    gf180mcu_fd_ip_sram__sram512x8m8wm1 u_sram0 (
        .CLK  (clk),
        .CEN  (cen0),
        .GWEN (gwen),
        .WEN  (8'h00),
        .A    (a_mac),
        .D    (d_mac),
        .Q    (rd0)
    );

    gf180mcu_fd_ip_sram__sram512x8m8wm1 u_sram1 (
        .CLK  (clk),
        .CEN  (cen1),
        .GWEN (gwen),
        .WEN  (8'h00),
        .A    (a_mac),
        .D    (d_mac),
        .Q    (rd1)
    );

    assign rd = addr9 ? rd1 : rd0;

`else
    reg [7:0] fpga_mem [0:1023];
    reg [7:0] fpga_q;
    
    always @(posedge clk) begin
        if (ena) begin
            if (we) fpga_mem[addr] <= wd;
            else    fpga_q <= fpga_mem[addr];
        end
    end
    
    assign rd = fpga_q;

`endif

endmodule
`default_nettype wire