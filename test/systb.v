`default_nettype none
`timescale 1ns / 1ps

module systb();
    reg clk;
    reg rst_n;
    reg ena;
    reg [7:0] ui_in;
    reg [7:0] uio_in;
    wire [7:0] uo_out;
    wire [7:0] uio_out;
    wire [7:0] uio_oe;

    tt_um_Voxel8 uut (
        .ui_in  (ui_in),
        .uo_out (uo_out),
        .uio_in (uio_in),
        .uio_out(uio_out),
        .uio_oe (uio_oe),
        .ena    (ena),
        .clk    (clk),
        .rst_n  (rst_n)
    );

    localparam CLKHALF = 20;
    localparam LIMP1 = 27;
    localparam BITP = 2 * CLKHALF * 16 * LIMP1;

    initial begin
        clk = 0;
        forever #CLKHALF clk = ~clk;
    end

    task send_byte;
        input [7:0] d;
        integer i;
        begin
            ui_in[0] = 1'b0;
            #BITP;
            for (i = 0 ; i<8 ; i = i+1) begin
                ui_in[0] = d[i];
                #BITP;
            end
            ui_in[0] = 1'b1;
            #BITP;
        end
    endtask

    reg [7:0] rxb;
    integer j;
    always begin
        @(negedge uo_out[0]);
        if (rst_n == 1'b1) begin
            #(BITP + BITP/2);
            for (j = 0; j < 8; j = j + 1) begin
                rxb[j] = uo_out[0];
                #BITP;
            end
            if (rxb != 8'h06) begin
                $write("%c", rxb);
                $fflush();
            end
        end
    end

    integer i;
    integer fd;
    integer plen;
    reg [7:0] prog [0:1023];

    initial begin
        #300_000_000;
        $display("\n--- TIMEOUT: CPU never halted ---");
        $finish;
    end

    initial begin
        fd = $fopen("test/sim_build/system.vcd", "w");
        if (fd == 0) $display("WARNING: test/sim_build does not exist, no waveform will be written");
        else $fclose(fd);
        $dumpfile("test/sim_build/system.vcd");
        $dumpvars(0, systb);

        fd = $fopen("test/p.hex", "r");
        if (fd == 0) begin
            $display("ERROR: test/p.hex not found, run vvp from the project root");
            $finish;
        end
        else $fclose(fd);
        $readmemh("test/p.hex" , prog);

        plen = 0;
        while (plen < 1024 && (^prog[plen] !== 1'bx)) plen = plen + 1;

        ena = 1;
        ui_in = 8'b00000011;
        uio_in = 8'h3C;
        rst_n = 0;

        #100;
        rst_n = 1;

        $display("--- CPU Booting ---");
        #(BITP * 2);
        send_byte(8'hA5);
        send_byte(plen[7:0]);
        send_byte(plen[15:8]);
        for (i = 0 ; i < plen ; i = i+1) send_byte(prog[i]);

        wait (uut.c_halt == 1'b1);
        #(BITP * 12);
        $display("\n--- CPU Halted ---");

        $finish;
    end
endmodule
`default_nettype wire