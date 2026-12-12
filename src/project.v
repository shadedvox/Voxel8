`default_nettype none

`ifdef USE_SILICON_ART
(* blackbox *)
module voxel8_art;
endmodule
`endif

module tt_um_Voxel8 (
    input  wire [7:0] ui_in,
    input  wire [7:0] uio_in,
    output wire [7:0] uo_out,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);

    wire [15:0] c_addr;
    wire [7:0]  c_wd;
    wire        c_rdr;
    wire        c_wdr;
    wire        c_halt;

    wire [7:0]  bc_rd;
    wire [9:0]  bs_addr;
    wire        bs_we;
    wire        bs_ena;
    wire [7:0]  bs_wd;
    wire        bu_txs;
    wire [7:0]  bu_txd;
    wire        bu_rxack;
    wire        bg_we;
    wire [3:0]  bg_addr;
    wire [7:0]  bg_wd;
    wire [3:0]  bt_addr;
    wire [7:0]  bt_wd;
    wire        bt_we;
    wire [3:0]  bi_addr;
    wire [7:0]  bi_wd;
    wire        bi_we;
    wire [3:0]  bsp_addr;
    wire [7:0]  bsp_wd;
    wire        bsp_we;

    wire [7:0]  s_rd;

    wire        s1_syout;
    wire [4:0]  s2_syout;
    wire [7:0]  s3_syout;
    wire [1:0]  bsel_sync;
    wire        b_rx16;
    wire        b_tx1;
    wire        ut_txr;
    wire [7:0]  ur_rxd;
    wire        ur_rxr;
    wire        ut_tx;

    wire        ul_lda;
    wire        ul_rxack;
    wire        ul_txs;
    wire [7:0]  ul_txd;
    wire [7:0]  ul_mwd;
    wire        ul_mwe;
    wire [9:0]  ul_maddr;

    wire [7:0]  g_rd;
    wire [7:0]  g_otp;

    wire [7:0]  t_rd;
    wire        t_pwmo;
    wire        t_pwme;

    wire [7:0]  i_rd;
    wire        i_en;
    wire        i_sda_out;
    wire        i_scl;

    wire [7:0]  spi_rd;
    wire        sp_mosi;
    wire        sp_sck;
    wire        sp_csn;
    wire        sp_en;

    wire [7:0] g_uio_oe;
    wire [7:0] g_uio_out;

    assign uo_out  = {t_pwme ? t_pwmo : g_otp[5] , g_otp[4:0], c_halt | ul_lda, ut_tx};
    assign uio_out = {g_uio_out[7:6], sp_en ? {sp_csn, 1'b0, sp_mosi, sp_sck} : g_uio_out[5:2], i_en ? 2'b00 : g_uio_out[1:0]};
    assign uio_oe  = {g_uio_oe[7:6], sp_en ? 4'b1011 : g_uio_oe[5:2], i_en ? {~i_scl, ~i_sda_out} : g_uio_oe[1:0]};

    sync2 #( .w(1), .rstv(1'b1) ) s1 (
        .clk(clk),
        .rstn(rst_n),
        .asyin(ui_in[0]),
        .syout(s1_syout)
    );

    sync2 #( .w(5), .rstv(1'b0) ) s2 (
        .clk(clk),
        .rstn(rst_n),
        .asyin(ui_in[7:3]),
        .syout(s2_syout)
    );

    sync2 #( .w(8), .rstv(1'b0) ) s3 (
        .clk(clk),
        .rstn(rst_n),
        .asyin(uio_in),
        .syout(s3_syout)
    );

    sync2 #( .w(2), .rstv(1'b0) ) s4 (
        .clk(clk),
        .rstn(rst_n),
        .asyin(ui_in[2:1]),
        .syout(bsel_sync)
    );

    baud b (
        .clk(clk),
        .rstn(rst_n),
        .bsel(bsel_sync),
        .rx16(b_rx16),
        .tx1(b_tx1)
    );

    uarttx u_tx (
        .clk(clk),
        .rstn(rst_n),
        .txt(b_tx1),
        .txs(ul_lda ? ul_txs : bu_txs),
        .txd(ul_lda ? ul_txd : bu_txd),
        .tx(ut_tx),
        .txr(ut_txr)
    );

    uartrx u_rx (
        .clk(clk),
        .rstn(rst_n),
        .rx16(b_rx16),
        .rx(s1_syout),
        .rxack(ul_lda ? ul_rxack : bu_rxack),
        .rxd(ur_rxd),
        .rxr(ur_rxr)
    );

    uart_loader ul (
        .clk(clk),
        .rstn(rst_n),
        .rxr(ur_rxr),
        .txr(ut_txr),
        .rxd(ur_rxd),
        .lda(ul_lda),
        .rxack(ul_rxack),
        .txs(ul_txs),
        .txd(ul_txd),
        .mwd(ul_mwd),
        .mwe(ul_mwe),
        .maddr(ul_maddr)
    );

    sramw sr (
        .clk(clk),
        .ena(ul_lda ? ul_mwe : bs_ena),
        .we(ul_lda ? ul_mwe : bs_we),
        .addr(ul_lda ? ul_maddr : bs_addr),
        .wd(ul_lda ? ul_mwd : bs_wd),
        .rd(s_rd)
    );

    cpu ucpu (
        .clk(clk),
        .rstn(rst_n & ~ul_lda),
        .rstvec(16'h0000),
        .rd(bc_rd),
        .addr(c_addr),
        .rdr(c_rdr),
        .wdr(c_wdr),
        .wd(c_wd),
        .halt(c_halt)
    );

    bus bs (
        .clk(clk),
        .rstn(rst_n),
        .c_addr(c_addr),
        .c_rdr(c_rdr),
        .c_wdr(c_wdr),
        .c_wd(c_wd),
        .c_rd(bc_rd),
        .s_addr(bs_addr),
        .s_we(bs_we),
        .s_ena(bs_ena),
        .s_wd(bs_wd),
        .s_rd(s_rd),
        .u_txs(bu_txs),
        .u_txd(bu_txd),
        .u_txr(ut_txr),
        .u_rxack(bu_rxack),
        .u_rxr(ur_rxr),
        .u_rxd(ur_rxd),
        .g_we(bg_we),
        .g_addr(bg_addr),
        .g_wd(bg_wd),
        .g_rd(g_rd),
        .t_we(bt_we),
        .t_addr(bt_addr),
        .t_wd(bt_wd),
        .t_rd(t_rd),
        .i_we(bi_we),
        .i_addr(bi_addr),
        .i_wd(bi_wd),
        .i_rd(i_rd),
        .spi_we(bsp_we),
        .spi_addr(bsp_addr),
        .spi_wd(bsp_wd),
        .spi_rd(spi_rd)
    );

    gpio g (
        .clk(clk),
        .rstn(rst_n),
        .we(bg_we),
        .addr(bg_addr),
        .wd(bg_wd),
        .inp({3'b0, s2_syout}),
        .rd(g_rd),
        .otp(g_otp),
        .uio_in(s3_syout),
        .uio_oe(g_uio_oe),
        .uio_out(g_uio_out)
    );

    timer t (
        .clk(clk),
        .rstn(rst_n),
        .we(bt_we),
        .addr(bt_addr),
        .wd(bt_wd),
        .rd(t_rd),
        .pwmo(t_pwmo),
        .pwme(t_pwme)
    );

    i2c i (
        .clk(clk),
        .rstn(rst_n),
        .we(bi_we),
        .addr(bi_addr),
        .wd(bi_wd),
        .rd(i_rd),
        .sda_in(s3_syout[0]),
        .sda_out(i_sda_out),
        .scl_out(i_scl),
        .i2c_en(i_en)
    );

    spi sp (
        .clk(clk),
        .rstn(rst_n),
        .we(bsp_we),
        .addr(bsp_addr),
        .wd(bsp_wd),
        .rd(spi_rd),
        .miso(s3_syout[4]),
        .mosi(sp_mosi),
        .sck(sp_sck),
        .csn(sp_csn),
        .spi_en(sp_en)
    );

`ifdef USE_SILICON_ART
    (* keep *)
    voxel8_art arty ();
`endif

    wire _unused = &{ena, ui_in, c_addr[15:10], g_otp[7:6], 1'b0};

endmodule
`default_nettype wire
