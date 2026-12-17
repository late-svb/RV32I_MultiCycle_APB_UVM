module apb_bram (
    input   logic        clk,
    input   logic [ 2:0] itype,
    input   logic        PSEL,
    input   logic        PENABLE,
    input   logic [31:0] PADDR,
    input   logic [31:0] PWDATA,
    input   logic        PWRITE,
    output  logic        PREADY,
    output  logic [31:0] PRDATA
);

    logic [31:0] dmem [0:127];

    assign PREADY = (PENABLE & PSEL) ? 1'b1:1'b0;

    // store
    always_ff @(posedge clk) begin
        if(PREADY & PWRITE) begin
            case(itype)
                3'b000 : begin
                    case(PADDR[1:0])
                        2'b00: dmem[PADDR[31:2]][ 7: 0] <= PWDATA[7:0];
                        2'b01: dmem[PADDR[31:2]][15: 8] <= PWDATA[7:0];
                        2'b10: dmem[PADDR[31:2]][23:16] <= PWDATA[7:0];
                        2'b11: dmem[PADDR[31:2]][31:24] <= PWDATA[7:0];
                    endcase
                end
                3'b001 : begin
                    case(PADDR[1])
                        1'b0 : dmem[PADDR[31:2]][15: 0] <= PWDATA[15:0];
                        1'b1 : dmem[PADDR[31:2]][31:16] <= PWDATA[15:0];
                    endcase
                end
                3'b010 :  dmem[PADDR[31:2]] <= PWDATA;
                default : dmem[PADDR[31:2]] <= dmem[PADDR[31:2]];
            endcase
        end
    end

    // load
    assign PRDATA = (PREADY) ? dmem[PADDR[31:2]]:32'hz;

endmodule
