module control_unit
    import rv32i_pkg::*;
(
    input   logic        clk,
    input   logic        rst_n,
    input   logic [31:0] instr_code,
    input   logic        ready,     // from APB requester
    output  logic        rf_we,
    output  logic        pc_en,
    output  logic        branch,
    output  logic        jal,
    output  logic        jalr,
    output  logic        alusrc_sel,
    output  logic [ 3:0] alu_control,
    output  logic [ 2:0] rf_srcsel,
    output  logic        bus_we,
    output  logic        transfer,  // to apb requester
    output  logic [ 2:0] itype      // instruction type :funct3
);

    logic [2:0] funct3;
    opcode_e    opcode;

    instr_rtype_e instr_rtype;
    instr_btype_e instr_btype;

    assign opcode = opcode_e'(instr_code[6:0]);
    assign funct3 = instr_code[14:12];

    assign instr_rtype = instr_rtype_e'(alu_control);
    assign instr_btype = instr_btype_e'(funct3);

    typedef enum logic [3:0] {
        FETCH,
        DECODE,
        EXECUTE,
        MEM,
        WB
    } state_e;

    state_e c_state, n_state;

    always_ff @(posedge clk) begin
        if(!rst_n)
            c_state <= FETCH;
        else
            c_state <= n_state;
    end
    always_comb begin
        n_state = c_state;
        case(c_state)
            FETCH:
                n_state = DECODE;
            DECODE:
                n_state = EXECUTE;
            EXECUTE:
                case(opcode)
                    OP_RTYPE, OP_BTYPE, OP_ITYPE, OP_ULTYPE, OP_UATYPE, OP_JTYPE, OP_JLTYPE :
                        n_state = FETCH;
                    OP_STYPE, OP_ILTYPE :
                        n_state = MEM;
                endcase
            MEM:
                    if(ready)
                        n_state = (opcode == OP_STYPE) ? FETCH : WB;
            WB:
                    n_state = FETCH;
        endcase
    end

    always_comb begin
        pc_en       = 1'b0;
        rf_we       = 1'b0;
        branch      = 1'b0;
        jal         = 1'b0;
        jalr        = 1'b0;
        alusrc_sel  = 1'b0;
        alu_control = 4'b0;   // {funct7[5], funct3}
        rf_srcsel   = 3'b000;       // To control for WB to reg_file
        bus_we      = 1'b0;
        transfer    = 1'b0;
        itype       = 3'b111;     // SW, LW
        case(c_state)
            FETCH:
                pc_en   =1'b1;
            //DECODE:
            EXECUTE: begin
                case(opcode)
                OP_RTYPE: begin      // R-type
                    rf_we       = 1'b1;
                    alusrc_sel  = 1'b0;
                    alu_control = {instr_code[30], funct3};
                    rf_srcsel   = 3'b000;     // To control for WB to reg_file, 0:alu_result, 1:drdata
                end
                OP_BTYPE: begin
                    branch      = 1'b1;
                    alusrc_sel  = 1'b0;
                    alu_control = {1'b0, funct3};
                end
                OP_STYPE: begin      // S-type
                    alusrc_sel  = 1'b1;
                    alu_control = 4'b0000;
                end
                OP_ITYPE: begin
                    rf_we       = 1'b1;
                    alusrc_sel  = 1'b1;     // To control for WB to reg_file
                    rf_srcsel   = 3'b000;
                    if (funct3 == 3'b101)
                        alu_control = {instr_code[30], funct3};
                    else
                        alu_control = {1'b0, funct3};
                end
                OP_ILTYPE: begin
                    alusrc_sel  = 1'b1;     // to calculate data mem addr
                    alu_control = 4'b0000;    // ADD RS1 + Imm
                end
                OP_ULTYPE: begin           // LUI
                    rf_we       = 1'b1;
                    rf_srcsel   = 3'b010;
                end
                OP_UATYPE: begin            // AUIPC
                    rf_we       = 1'b1;
                    rf_srcsel   = 3'b011;
                end
                OP_JTYPE: begin
                    rf_we       = 1'b1;
                    rf_srcsel   = 3'b100;
                    jal         = 1'b1;
                end
                OP_JLTYPE: begin
                    rf_we       = 1'b1;
                    rf_srcsel   = 3'b100;
                    jalr        = 1'b1;
                end
            endcase
            end
            MEM: begin
                itype     = funct3;
                transfer  = 1'b1;    // to APB requester
                if(opcode == OP_STYPE) bus_we = 1'b1;
            end
            WB : begin
                rf_we       = 1'b1;
                rf_srcsel   = 3'b001;
            end
        endcase
    end
endmodule
