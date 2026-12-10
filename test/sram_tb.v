`timescale 1ns / 1ps
module sram_wrap_tb;
    reg         clk = 0;
    reg         en, we;
    reg  [9:0]  addr;
    reg  [7:0]  wdata;
    wire [7:0]  rdata;

    sramw dut (.clk(clk), .ena(en), .we(we), .addr(addr),
               .wd(wdata), .rd(rdata));

    always #50 clk = ~clk;
    integer i, errors;
    reg [7:0] got, got2;

    function [7:0] pat(input integer ad);
        pat = (ad * 37 + 11 + (ad >> 8) * 101) & 255;
    endfunction

    task fail(input [255:0] name, input [7:0] g, input [7:0] e);
        begin
            errors = errors + 1;
            if (errors <= 10)
                $display("FAIL %0s: got %h, expected %h", name, g, e);
        end
    endtask

    task write(input [9:0] ad, input [7:0] d);
        begin
            @(posedge clk); #1;
            en = 1; we = 1; addr = ad; wdata = d;
            @(posedge clk); #1;
            en = 0; we = 0;
        end
    endtask

    task read(input [9:0] ad, output [7:0] d);
        begin
            @(posedge clk); #1;
            en = 1; we = 0; addr = ad;
            @(posedge clk);
            @(negedge clk);
            d = rdata;
            @(posedge clk); #1;
            en = 0;
        end
    endtask

    task check(input [9:0] ad, input [7:0] expv);
        begin
            read(ad, got);
            if (got !== expv) fail("addr", got, expv);
        end
    endtask

    task read_pair(input [9:0] a1, input [9:0] a2, output [7:0] d1, output [7:0] d2);
        begin
            @(posedge clk); #1;
            en = 1; we = 0; addr = a1;
            @(posedge clk); #1;
            addr = a2;
            @(negedge clk);
            d1 = rdata;
            @(posedge clk); #1;
            en = 0;
            @(negedge clk);
            d2 = rdata;
        end
    endtask

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, sram_wrap_tb);
        errors = 0; en = 0; we = 0; addr = 0; wdata = 0;
        repeat (3) @(posedge clk);

        for (i = 0; i < 1024; i = i + 1) write(i[9:0], pat(i));
        for (i = 1023; i >= 0; i = i - 1) check(i[9:0], pat(i));

        write(10'd5, 8'h11);
        write(10'd517, 8'h22);
        check(10'd5, 8'h11);
        check(10'd517, 8'h22);
        write(10'd1023, 8'hA5);
        check(10'd1023, 8'hA5);
        check(10'd511, pat(511));
        check(10'd512, pat(512));
        check(10'd0, pat(0));

        read_pair(10'd517, 10'd5, got, got2);
        if (got !== 8'h22) fail("pair bank1 then bank0, first", got, 8'h22);
        if (got2 !== 8'h11) fail("pair bank1 then bank0, second", got2, 8'h11);

        read_pair(10'd5, 10'd517, got, got2);
        if (got !== 8'h11) fail("pair bank0 then bank1, first", got, 8'h11);
        if (got2 !== 8'h22) fail("pair bank0 then bank1, second", got2, 8'h22);

        read(10'd517, got);
        addr = 10'd5;
        repeat (4) @(negedge clk);
        if (rdata !== 8'h22) fail("hold after bank1 read", rdata, 8'h22);

        read(10'd5, got);
        addr = 10'd517;
        repeat (4) @(negedge clk);
        if (rdata !== 8'h11) fail("hold after bank0 read", rdata, 8'h11);

        @(posedge clk); #1;
        en = 1; we = 1; addr = 10'd519; wdata = 8'h3C;
        @(posedge clk); #1;
        en = 1; we = 0; addr = 10'd519;
        @(posedge clk);
        @(negedge clk);
        if (rdata !== 8'h3C) fail("back-to-back write then read", rdata, 8'h3C);

        if (errors == 0) $display("SRAM TEST PASSED");
        else             $display("SRAM TEST FAILED: %0d errors", errors);
        $finish;
    end
endmodule