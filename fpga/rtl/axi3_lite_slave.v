// Einfacher AXI-Slave für den M_AXI_GP0-Port des Zynq.
//
// Der GP-Port spricht AXI3 mit IDs. Dieser Slave unterstützt nur
// Einzelzugriffe (AxLEN = 0), wie sie bei 32-Bit-Registerzugriffen aus
// Linux entstehen. Die IDs werden gemerkt und in der Antwort zurückgegeben.
//
// Nach außen bietet er eine schlichte Registerschnittstelle:
//   reg_wr  einen Takt lang 1 -> reg_waddr/reg_wdata/reg_wstrb gültig
//   reg_rd  einen Takt lang 1 -> reg_raddr gültig, reg_rdata spätestens
//           einen Takt danach (registriert oder kombinatorisch)
`default_nettype none

module axi3_lite_slave #(
    parameter ADDR_BITS = 12,
    parameter ID_BITS   = 12
) (
    input  wire                 clk,
    input  wire                 rst_n,

    // Schreibadresse
    input  wire [31:0]          awaddr,
    input  wire [ID_BITS-1:0]   awid,
    input  wire                 awvalid,
    output reg                  awready,
    // Schreibdaten
    input  wire [31:0]          wdata,
    input  wire [3:0]           wstrb,
    input  wire                 wvalid,
    output reg                  wready,
    // Schreibantwort
    output reg  [ID_BITS-1:0]   bid,
    output wire [1:0]           bresp,
    output reg                  bvalid,
    input  wire                 bready,
    // Leseadresse
    input  wire [31:0]          araddr,
    input  wire [ID_BITS-1:0]   arid,
    input  wire                 arvalid,
    output reg                  arready,
    // Lesedaten
    output reg  [ID_BITS-1:0]   rid,
    output reg  [31:0]          rdata,
    output wire [1:0]           rresp,
    output wire                 rlast,
    output reg                  rvalid,
    input  wire                 rready,

    // Registerschnittstelle
    output reg  [ADDR_BITS-1:0] reg_waddr,
    output reg  [ADDR_BITS-1:0] reg_raddr,
    output reg                  reg_wr,
    output reg  [31:0]          reg_wdata,
    output reg  [3:0]           reg_wstrb,
    output reg                  reg_rd,
    input  wire [31:0]          reg_rdata
);
    assign bresp = 2'b00;
    assign rresp = 2'b00;
    assign rlast = 1'b1;

    // ---------------- Schreiben ----------------
    reg have_aw, have_w;

    always @(posedge clk) begin
        reg_wr <= 1'b0;
        if (!rst_n) begin
            awready <= 1'b0;
            wready  <= 1'b0;
            bvalid  <= 1'b0;
            have_aw <= 1'b0;
            have_w  <= 1'b0;
        end else begin
            awready <= 1'b0;
            wready  <= 1'b0;

            if (awvalid && !have_aw && !awready && !bvalid) begin
                awready <= 1'b1;
                have_aw <= 1'b1;
                reg_waddr <= awaddr[ADDR_BITS-1:0];
                bid     <= awid;
            end
            if (wvalid && !have_w && !wready && !bvalid) begin
                wready    <= 1'b1;
                have_w    <= 1'b1;
                reg_wdata <= wdata;
                reg_wstrb <= wstrb;
            end
            if (have_aw && have_w && !bvalid) begin
                reg_wr  <= 1'b1;
                bvalid  <= 1'b1;
                have_aw <= 1'b0;
                have_w  <= 1'b0;
            end
            if (bvalid && bready)
                bvalid <= 1'b0;
        end
    end

    // ---------------- Lesen ----------------
    reg rd_pending;

    always @(posedge clk) begin
        reg_rd <= 1'b0;
        if (!rst_n) begin
            arready    <= 1'b0;
            rvalid     <= 1'b0;
            rd_pending <= 1'b0;
        end else begin
            arready <= 1'b0;
            if (arvalid && !arready && !rd_pending && !rvalid) begin
                arready    <= 1'b1;
                rid        <= arid;
                reg_raddr  <= araddr[ADDR_BITS-1:0];
                reg_rd     <= 1'b1;
                rd_pending <= 1'b1;
            end
            if (rd_pending && !reg_rd) begin
                rdata      <= reg_rdata;
                rvalid     <= 1'b1;
                rd_pending <= 1'b0;
            end
            if (rvalid && rready)
                rvalid <= 1'b0;
        end
    end

endmodule
