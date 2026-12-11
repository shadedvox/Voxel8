`default_nettype none
`timescale 1ns / 1ps

module sram1k_tb;
    reg        clk;
    reg        rst_n;
    reg        ena;
    reg  [7:0] ui_in;
    reg  [7:0] uio_in;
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

    `ifdef SLOWCLK
        localparam CLKHALF = 40;
    `else
        localparam CLKHALF = 20;
    `endif
    localparam LIMP1   = 27;
    localparam BITP    = 2 * CLKHALF * 16 * LIMP1;
    localparam IMGLEN  = 1024;
`ifdef EXTRA
    localparam SENDLEN = 1025;
`else
    localparam SENDLEN = 1024;
`endif

    initial begin
        clk = 0;
        forever #CLKHALF clk = ~clk;
    end

    task send_byte;
        input [7:0] d;
        integer k;
        begin
            ui_in[0] = 1'b0;
            #BITP;
            for (k = 0; k < 8; k = k + 1) begin
                ui_in[0] = d[k];
                #BITP;
            end
            ui_in[0] = 1'b1;
            #BITP;
        end
    endtask

    reg [7:0] img [0:1023];
    integer   wp;

    task e1;
        input [7:0] a;
        begin
            img[wp] = a;
            wp = wp + 1;
        end
    endtask

    task e2;
        input [7:0] a, b;
        begin
            e1(a); e1(b);
        end
    endtask

    task e3;
        input [7:0] a, b, c;
        begin
            e1(a); e1(b); e1(c);
        end
    endtask

    task org;
        input integer a;
        begin
            wp = a;
        end
    endtask

    task at;
        input integer a;
        begin
            if (wp !== a) begin
                $display("BUILD ERROR: expected %h, assembled up to %h", a, wp);
                $finish;
            end
        end
    endtask

    task build_image;
        integer k;
        begin
            for (k = 0; k < 1024; k = k + 1) img[k] = 8'h01;

            org(16'h0000);
            e3(8'h60, 8'hFF, 8'h01);

            org(16'h01FF);
            e2(8'h10, 8'h5A);
            e3(8'h60, 8'h00, 8'h03);

            org(16'h0300);
            e2(8'h29, 8'h5A);
            e3(8'h62, 8'hA0, 8'h03);
            at(16'h0305);

            e2(8'h10, 8'h11);
            e3(8'h51, 8'h10, 8'h00);
            e2(8'h10, 8'h22);
            e3(8'h51, 8'h10, 8'h02);
            e3(8'h50, 8'h10, 8'h00);
            e2(8'h29, 8'h11);
            e3(8'h62, 8'hA3, 8'h03);
            e3(8'h50, 8'h10, 8'h02);
            e2(8'h29, 8'h22);
            e3(8'h62, 8'hA3, 8'h03);
            at(16'h031F);

            e2(8'h10, 8'h3C);
            e1(8'h58);
            e2(8'h10, 8'h00);
            e1(8'h59);
            e2(8'h29, 8'h3C);
            e3(8'h62, 8'hA6, 8'h03);
            e3(8'h5A, 8'hB8, 8'h03);
            e2(8'h29, 8'h77);
            e3(8'h62, 8'hA6, 8'h03);
            at(16'h0332);

            e2(8'h12, 8'h01);
            e2(8'h13, 8'hF0);
            at(16'h0336);
            e1(8'h43);
            e1(8'h53);
            e1(8'h54);
            e1(8'h43);
            e2(8'h29, 8'h10);
            e3(8'h62, 8'h36, 8'h03);
            at(16'h033F);
            e2(8'h12, 8'h01);
            e2(8'h13, 8'hF0);
            at(16'h0343);
            e1(8'h52);
            e1(8'h47);
            e1(8'h25);
            e3(8'h62, 8'hA9, 8'h03);
            e1(8'h54);
            e1(8'h43);
            e2(8'h29, 8'h10);
            e3(8'h62, 8'h43, 8'h03);
            at(16'h0350);

            e3(8'h50, 8'hFF, 8'h03);
            e2(8'h29, 8'h5A);
            e3(8'h62, 8'hAC, 8'h03);
            at(16'h0358);

            e2(8'h12, 8'h02);
            e2(8'h13, 8'h04);
            at(16'h035C);
            e1(8'h43);
            e1(8'h53);
            e1(8'h54);
            e1(8'h42);
            e2(8'h29, 8'h03);
            e3(8'h62, 8'h5C, 8'h03);
            at(16'h0365);
            e2(8'h12, 8'h02);
            e2(8'h13, 8'h04);
            at(16'h0369);
            e1(8'h52);
            e1(8'h47);
            e1(8'h25);
            e3(8'h62, 8'hAF, 8'h03);
            e1(8'h54);
            e1(8'h42);
            e2(8'h29, 8'h03);
            e3(8'h62, 8'h69, 8'h03);
            at(16'h0376);

            e2(8'h12, 8'h00);
            e2(8'h13, 8'h20);
            at(16'h037A);
            e1(8'h43);
            e1(8'h53);
            e1(8'h54);
            e1(8'h42);
            e2(8'h29, 8'h01);
            e3(8'h62, 8'h7A, 8'h03);
            at(16'h0383);
            e2(8'h12, 8'h00);
            e2(8'h13, 8'h20);
            at(16'h0387);
            e1(8'h52);
            e1(8'h47);
            e1(8'h25);
            e3(8'h62, 8'hB2, 8'h03);
            e1(8'h54);
            e1(8'h42);
            e2(8'h29, 8'h01);
            e3(8'h62, 8'h87, 8'h03);
            at(16'h0394);
            e3(8'h60, 8'hB5, 8'h03);

            org(16'h03A0);
            e3(8'h10, 8'hE1, 8'h01);
            e3(8'h10, 8'hE2, 8'h01);
            e3(8'h10, 8'hE3, 8'h01);
            e3(8'h10, 8'hE4, 8'h01);
            e3(8'h10, 8'hE5, 8'h01);
            e3(8'h10, 8'hE6, 8'h01);
            e3(8'h10, 8'hE7, 8'h01);
            at(16'h03B5);
            e3(8'h10, 8'h99, 8'h01);
            at(16'h03B8);
            e3(8'h10, 8'h77, 8'h5B);

            img[16'h03FF] = 8'h5A;
        end
    endtask

    reg [7:0] ref_mem [0:1023];
    reg       ref_ok  [0:1023];
    reg       pend;
    reg [9:0] paddr;
    reg       hold_ok;
    reg [7:0] hold_val;
    reg       have_last;
    reg       last_bank;
    integer   errors;
    integer   rd_chk0, rd_chk1, wr0, wr1, holds, xb;

    always @(posedge clk) begin
        if (rst_n === 1'b1) begin
            if (pend) begin
                if (ref_ok[paddr]) begin
                    if (uut.s_rd !== ref_mem[paddr]) begin
                        errors = errors + 1;
                        if (errors <= 10)
                            $display("MISMATCH read %h: got %h expected %h at %0t", paddr, uut.s_rd, ref_mem[paddr], $time);
                    end
                    if (paddr[9]) rd_chk1 = rd_chk1 + 1;
                    else          rd_chk0 = rd_chk0 + 1;
                    hold_ok  = 1'b1;
                    hold_val = ref_mem[paddr];
                end
                else hold_ok = 1'b0;
            end
            else if (hold_ok) begin
                holds = holds + 1;
                if (uut.s_rd !== hold_val) begin
                    errors = errors + 1;
                    if (errors <= 10)
                        $display("MISMATCH hold: got %h expected %h at %0t", uut.s_rd, hold_val, $time);
                end
            end

            pend = 1'b0;

            if (uut.sr.ena === 1'b1) begin
                hold_ok = 1'b0;
                if (uut.sr.we === 1'b1) begin
                    ref_mem[uut.sr.addr] = uut.sr.wd;
                    ref_ok[uut.sr.addr]  = 1'b1;
                    if (uut.sr.addr[9]) wr1 = wr1 + 1;
                    else                wr0 = wr0 + 1;
                end
                else begin
                    pend  = 1'b1;
                    paddr = uut.sr.addr;
                end
                if (have_last && (last_bank !== uut.sr.addr[9])) xb = xb + 1;
                have_last = 1'b1;
                last_bank = uut.sr.addr[9];
            end
        end
    end

    integer wcount;

    always @(posedge clk) begin
        if (rst_n === 1'b1 && uut.ul_lda === 1'b1 && uut.ul_mwe === 1'b1) begin
            if (wcount >= 1024) begin
                errors = errors + 1;
                $display("LOADER wrote past 1023");
            end
            else begin
                if (uut.ul_maddr !== wcount[9:0]) begin
                    errors = errors + 1;
                    if (errors <= 10)
                        $display("LOADER address %h, expected %h", uut.ul_maddr, wcount[9:0]);
                end
                if (uut.ul_mwd !== img[wcount]) begin
                    errors = errors + 1;
                    if (errors <= 10)
                        $display("LOADER data %h at %h, expected %h", uut.ul_mwd, wcount[9:0], img[wcount]);
                end
            end
            wcount = wcount + 1;
        end
    end

    reg [7:0] rxb;
    reg [7:0] first_rx;
    integer   nrx;
    integer   j;

    always begin
        @(negedge uo_out[0]);
        if (rst_n === 1'b1) begin
            #(BITP + BITP / 2);
            for (j = 0; j < 8; j = j + 1) begin
                rxb[j] = uo_out[0];
                #BITP;
            end
            if (nrx == 0) first_rx = rxb;
            nrx = nrx + 1;
        end
    end

    initial begin
        #800_000_000;
        $display("TIMEOUT: CPU never halted, ra=%h pc=%h", uut.ucpu.ra, uut.ucpu.pc);
        $finish;
    end

    integer i;
    reg [15:0] slen;

    initial begin
`ifdef DUMP
        $dumpfile("test/sim_build/sram1k.vcd");
        $dumpvars(0, sram1k_tb);
`endif
        errors = 0; rd_chk0 = 0; rd_chk1 = 0; wr0 = 0; wr1 = 0;
        holds = 0; xb = 0; wcount = 0; nrx = 0; first_rx = 8'h00;
        pend = 1'b0; hold_ok = 1'b0; have_last = 1'b0; last_bank = 1'b0;
        paddr = 10'd0; hold_val = 8'h00;
        for (i = 0; i < 1024; i = i + 1) begin
            ref_mem[i] = 8'h00;
            ref_ok[i]  = 1'b0;
        end
        slen = SENDLEN;
        build_image;

        ena = 1;
        ui_in = 8'b00000011;
        uio_in = 8'h3C;
        rst_n = 0;
        #100;
        rst_n = 1;
        #(BITP * 2);

        send_byte(8'hA5);
        send_byte(slen[7:0]);
        send_byte(slen[15:8]);
        for (i = 0; i < IMGLEN; i = i + 1) send_byte(img[i]);
`ifdef EXTRA
        send_byte(8'hAA);
`endif

        wait (uut.c_halt == 1'b1);
        #(BITP * 2);

        if (uut.ucpu.ra !== 8'h99) begin
            errors = errors + 1;
            $display("PROGRAM RESULT ra=%h (99 = pass, E1..E7 = failing test number)", uut.ucpu.ra);
        end
        if (uut.ucpu.sp !== 16'h03FF) begin
            errors = errors + 1;
            $display("SP ended at %h, expected 03FF", uut.ucpu.sp);
        end
        if (wcount !== 1024) begin
            errors = errors + 1;
            $display("LOADER wrote %0d bytes, expected 1024", wcount);
        end
        if (nrx < 1 || first_rx !== 8'h06) begin
            errors = errors + 1;
            $display("ACK not received, got %0d bytes, first %h", nrx, first_rx);
        end
        if (rd_chk0 == 0 || rd_chk1 == 0 || wr0 == 0 || wr1 == 0 || holds == 0 || xb == 0) begin
            errors = errors + 1;
            $display("COVERAGE too low");
        end

        $display("reads checked bank0=%0d bank1=%0d, writes bank0=%0d bank1=%0d", rd_chk0, rd_chk1, wr0, wr1);
        $display("idle hold checks=%0d, bank switches=%0d", holds, xb);
        if (errors == 0) $display("1KB SRAM SYSTEM TEST PASSED");
        else             $display("1KB SRAM SYSTEM TEST FAILED: %0d errors", errors);
        $finish;
    end
endmodule
`default_nettype wire