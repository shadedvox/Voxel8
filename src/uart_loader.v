`default_nettype none
module uart_loader ( input clk , input rstn ,
    input rxr , input txr , input [7:0] rxd , output reg rxack , output reg txs , output reg [7:0] txd,
    output reg lda , output reg mwe , output reg [9:0] maddr , output reg [7:0] mwd);

    localparam [2:0] W = 3'd0 , LENLO = 3'd1 , LENHI = 3'd2 , RCV = 3'd3 , SACK = 3'd4 , DONE = 3'd5;

    reg [2:0] s;
    reg [15:0] bc;
    reg [15:0] len;

    always @(posedge clk) begin
        if (~rstn) begin
            s <= W;
            bc <= 16'b0;
            len <= 16'b0;
            lda <= 1'b1;
        end
        else begin
            case (s)
                W : begin
                    lda <= 1'b1;
                    if (rxr & (rxd == 8'hA5)) s <= LENLO;
                    else s <= W;
                end
                LENLO : begin
                    if (rxr) begin
                        len[7:0] <= rxd;
                        s <= LENHI;
                    end
                    else s <= LENLO;
                end
                LENHI : begin
                    if (rxr) begin
                        len[15:8] <= rxd;
                        bc <= 16'd0;
                        if ({rxd, len[7:0]} == 16'b0) s <= SACK;
                        else s <= RCV;
                    end
                    else s <= LENHI;
                end
                RCV : begin
                    if (rxr) begin
                        if (bc + 16'd1 == len) s <= SACK;
                        else begin
                            bc <= bc + 16'd1;
                            s <= RCV;
                        end
                    end
                    else s <= RCV;
                end
                SACK : begin
                    if (txr) s <= DONE;
                    else s <= SACK;
                end
                DONE : lda <= 1'b0;
                default : ;
            endcase
        end
    end

    always @(*) begin
        mwd = rxd;
        maddr = bc[9:0];
        txd = 8'h06;
        rxack = (rxr && (s == W || s == LENLO || s == LENHI || s == RCV)) ? 1'b1 : 1'b0;
        mwe = (rxr && (s == RCV) && (bc[15:10] == 6'd0)) ? 1'b1 : 1'b0;
        txs = (txr && (s == SACK)) ? 1'b1 : 1'b0;
    end

endmodule
`default_nettype wire
