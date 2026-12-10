`default_nettype none
module sramw ( 
    input  wire       clk, 
    input  wire       ena, 
    input  wire       we, 
    input  wire [9:0] addr, 
    input  wire [7:0] wd, 
    output wire [7:0] rd
);

`ifdef SIM
    reg [7:0] fpga_mem [0:1023];
    reg [7:0] fpga_q;
    
    always @(posedge clk) begin
        if (ena) begin
            if (we) fpga_mem[addr] <= wd;
            else    fpga_q <= fpga_mem[addr];
        end
    end
    
    assign rd = fpga_q;

`else
    wire [7:0] rd0, rd1;
    reg addr9;
    always @(posedge clk)
        addr9 <= ena ? addr[9] : addr9;

    gf180mcu_fd_ip_sram__sram512x8m8wm1 u_sram0 (
        .CLK  (clk),
        .CEN  (~(ena & ~addr[9])),
        .GWEN (~we),
        .WEN  (8'h00),
        .A    (addr[8:0]),
        .D    (wd),
        .Q    (rd0)
    );

    gf180mcu_fd_ip_sram__sram512x8m8wm1 u_sram1 (
        .CLK  (clk),
        .CEN  (~(ena & addr[9])),
        .GWEN (~we),
        .WEN  (8'h00),
        .A    (addr[8:0]),
        .D    (wd),
        .Q    (rd1)
    );

    assign rd = addr9 ? rd1 : rd0;

`endif

endmodule
`default_nettype wire
