`timescale 1ns/1ps

`include "uvm_macros.svh"
import uvm_pkg::*;

interface rv32i_if(input logic clk);
    logic        rst_n;
    logic [31:0] instr_code;
    logic [31:0] bus_rdata;
    logic        ready;
    logic [31:0] instr_addr;
    logic [31:0] bus_addr;
    logic [31:0] bus_wdata;
    logic        bus_we;
    logic        transfer;
    logic [2:0]  itype;
endinterface


class rv32i_seq_item extends uvm_sequence_item;

    rand logic [31:0] instr_code;

    logic        rst_n;
    logic [31:0] bus_rdata;
    logic        ready;
    logic [31:0] instr_addr;
    logic [31:0] bus_addr;
    logic [31:0] bus_wdata;
    logic        bus_we;
    logic        transfer;
    logic [2:0]  itype;

    time sample_time;

    constraint c_instr {
        instr_code[6:0] inside {7'b0110011, 7'b0010011};

        if (instr_code[6:0] == 7'b0110011) {
            if (instr_code[14:12] == 3'b000)
                instr_code[31:25] inside {7'b0000000, 7'b0100000};
            else if (instr_code[14:12] == 3'b001)
                instr_code[31:25] == 7'b0000000;
            else if (instr_code[14:12] == 3'b010)
                instr_code[31:25] == 7'b0000000;
            else if (instr_code[14:12] == 3'b011)
                instr_code[31:25] == 7'b0000000;
            else if (instr_code[14:12] == 3'b100)
                instr_code[31:25] == 7'b0000000;
            else if (instr_code[14:12] == 3'b101)
                instr_code[31:25] inside {7'b0000000, 7'b0100000};
            else if (instr_code[14:12] == 3'b110)
                instr_code[31:25] == 7'b0000000;
            else if (instr_code[14:12] == 3'b111)
                instr_code[31:25] == 7'b0000000;
        }

        if (instr_code[6:0] == 7'b0010011) {
            if (instr_code[14:12] == 3'b001)
                instr_code[31:25] == 7'b0000000;
            else if (instr_code[14:12] == 3'b101)
                instr_code[31:25] inside {7'b0000000, 7'b0100000};
        }
    }

    function new(string name = "rv32i_seq_item");
        super.new(name);
    endfunction

    `uvm_object_utils_begin(rv32i_seq_item)
        `uvm_field_int(instr_code, UVM_DEFAULT)
        `uvm_field_int(rst_n, UVM_DEFAULT)
        `uvm_field_int(bus_rdata, UVM_DEFAULT)
        `uvm_field_int(ready, UVM_DEFAULT)
        `uvm_field_int(instr_addr, UVM_DEFAULT)
        `uvm_field_int(bus_addr, UVM_DEFAULT)
        `uvm_field_int(bus_wdata, UVM_DEFAULT)
        `uvm_field_int(bus_we, UVM_DEFAULT)
        `uvm_field_int(transfer, UVM_DEFAULT)
        `uvm_field_int(itype, UVM_DEFAULT)
    `uvm_object_utils_end

endclass


class rv32i_sequence extends uvm_sequence #(rv32i_seq_item);

    `uvm_object_utils(rv32i_sequence)

    function new(string name = "rv32i_seq");
        super.new(name);
    endfunction

    virtual task body();
        rv32i_seq_item r_item;

        repeat (1000000) begin
            r_item = rv32i_seq_item::type_id::create("r_item");

            start_item(r_item);

            if (!r_item.randomize())
                `uvm_error("SEQ", "Randomization failed")

            r_item.bus_rdata = 32'd0;

            finish_item(r_item);
        end
    endtask

endclass

// 여기부터 추가
class shift_test_sequence extends uvm_sequence #(rv32i_seq_item);

    `uvm_object_utils(shift_test_sequence)

    function new(string name = "shift_test_seq");
        super.new(name);
    endfunction

    virtual task body();
        rv32i_seq_item r_item;

        // ADDI x3, x0, 32
        r_item = rv32i_seq_item::type_id::create("r_item");
        start_item(r_item);
        r_item.instr_code = 32'h0200_0193;
        r_item.bus_rdata  = 32'd0;
        finish_item(r_item);

        // ADDI x4, x0, 1
        r_item = rv32i_seq_item::type_id::create("r_item");
        start_item(r_item);
        r_item.instr_code = 32'h0010_0213;
        r_item.bus_rdata  = 32'd0;
        finish_item(r_item);

        // SRL x5, x3, x4
        // 32 >> 1 = 16
        r_item = rv32i_seq_item::type_id::create("r_item");
        start_item(r_item);
        r_item.instr_code = 32'h0041_D2B3;
        r_item.bus_rdata  = 32'd0;
        finish_item(r_item);

        // SRLI x6, x3, 5
        // 32 >> 5 = 1
        r_item = rv32i_seq_item::type_id::create("r_item");
        start_item(r_item);
        r_item.instr_code = 32'h0051_D313;
        r_item.bus_rdata  = 32'd0;
        finish_item(r_item);

    endtask

endclass
// 여기까지 추가

class rv32i_driver extends uvm_driver #(rv32i_seq_item);

    `uvm_component_utils(rv32i_driver)

    virtual rv32i_if r_if;
    rv32i_seq_item r_item;

    logic [31:0] current_pc;

    function new(string name = "rv32i_drv", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if (!uvm_config_db#(virtual rv32i_if)::get(this, "", "r_if", r_if))
            `uvm_fatal("DRV", "unable to access rv32i interface")
    endfunction

    virtual task run_phase(uvm_phase phase);
        super.run_phase(phase);

        r_if.rst_n      <= 1'b0;
        r_if.instr_code <= 32'h0000_0013;
        r_if.bus_rdata  <= 32'd0;
        r_if.ready      <= 1'b0;

        repeat (2)
            @(negedge r_if.clk);

        r_if.rst_n <= 1'b1;

        forever begin
            seq_item_port.get_next_item(r_item);

            r_if.instr_code <= r_item.instr_code;
            r_if.bus_rdata  <= r_item.bus_rdata;

            current_pc = r_if.instr_addr;

            do begin
                @(negedge r_if.clk);

                if (r_if.transfer)
                    r_if.ready <= 1'b1;
                else
                    r_if.ready <= 1'b0;

            end while (r_if.instr_addr == current_pc);

            r_if.ready <= 1'b0;
            seq_item_port.item_done();
        end
    endtask

endclass


class rv32i_monitor extends uvm_monitor;

    `uvm_component_utils(rv32i_monitor)

    uvm_analysis_port #(rv32i_seq_item) send;

    virtual rv32i_if r_if;

    rv32i_seq_item r_item;
    rv32i_seq_item prev_item;

    logic [31:0] prev_pc;
    bit have_prev = 1'b0;

    function new(string name = "rv32i_mon", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if (!uvm_config_db#(virtual rv32i_if)::get(this, "", "r_if", r_if))
            `uvm_fatal("MON", "unable to access rv32i interface")

        send = new("send", this);
    endfunction

    virtual task run_phase(uvm_phase phase);
        super.run_phase(phase);

        forever begin
            @(posedge r_if.clk);
            #1ps;

            r_item = rv32i_seq_item::type_id::create("r_item", this);

            r_item.rst_n       = r_if.rst_n;
            r_item.instr_code  = r_if.instr_code;
            r_item.bus_rdata   = r_if.bus_rdata;
            r_item.ready       = r_if.ready;
            r_item.instr_addr  = r_if.instr_addr;
            r_item.bus_addr    = r_if.bus_addr;
            r_item.bus_wdata   = r_if.bus_wdata;
            r_item.bus_we      = r_if.bus_we;
            r_item.transfer    = r_if.transfer;
            r_item.itype       = r_if.itype;
            r_item.sample_time = $time;

            if (!r_item.rst_n) begin
                have_prev = 1'b0;
            end
            else if (!have_prev) begin
                prev_item = r_item;
                prev_pc   = r_item.instr_addr;
                have_prev = 1'b1;
            end
            else if (r_item.instr_addr != prev_pc) begin
                send.write(prev_item);

                prev_item = r_item;
                prev_pc   = r_item.instr_addr;
            end
            else begin
                prev_item = r_item;
            end
        end
    endtask

endclass


class rv32i_agent extends uvm_agent;

    `uvm_component_utils(rv32i_agent)

    rv32i_driver drv;
    rv32i_monitor mon;
    uvm_sequencer #(rv32i_seq_item) sqr;

    function new(string name = "rv32i_agt", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        drv = rv32i_driver::type_id::create("drv", this);
        mon = rv32i_monitor::type_id::create("mon", this);
        sqr = new("sqr", this);
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);

        drv.seq_item_port.connect(sqr.seq_item_export);
    endfunction

endclass


class rv32i_scoreboard extends uvm_scoreboard;

    `uvm_component_utils(rv32i_scoreboard)

    uvm_analysis_imp #(rv32i_seq_item, rv32i_scoreboard) recv;

    logic [31:0] rv32i_reg [0:31];
    logic [31:0] rs1, rs2;
    logic [4:0]  rs1_addr, rs2_addr, rd;
    logic [31:0] imm_ext;
    logic [4:0]  shamt;
    logic [2:0]  funct3;
    logic [6:0]  opcode;
    logic [31:0] expected_result;

    int pass_cnt = 0;
    int fail_cnt = 0;
    int i;

    function new(string name = "rv32i_scb", uvm_component parent = null);
        super.new(name, parent);

        for (i = 0; i < 32; i = i + 1)
            rv32i_reg[i] = 32'd0;
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        recv = new("recv", this);
    endfunction

    virtual function void write(rv32i_seq_item r_item);

        if (!r_item.rst_n)
            return;

        opcode   = r_item.instr_code[6:0];
        funct3   = r_item.instr_code[14:12];
        rs1_addr = r_item.instr_code[19:15];
        rs2_addr = r_item.instr_code[24:20];
        rd       = r_item.instr_code[11:7];

        rs1 = rv32i_reg[rs1_addr];
        rs2 = rv32i_reg[rs2_addr];

        imm_ext = {
            {20{r_item.instr_code[31]}},
            r_item.instr_code[31:20]
        };

        shamt = r_item.instr_code[24:20];

        expected_result = 32'd0;

        if (opcode == 7'b0110011) begin
            case (funct3)
                3'b000: begin
                    if (r_item.instr_code[30] == 1'b0)
                        expected_result = rs1 + rs2;
                    else
                        expected_result = rs1 - rs2;
                end

                3'b001: expected_result = rs1 << rs2[4:0];

                3'b010:
                    expected_result =
                    ($signed(rs1) < $signed(rs2)) ? 32'd1 : 32'd0;

                3'b011:
                    expected_result = (rs1 < rs2) ? 32'd1 : 32'd0;

                3'b100: expected_result = rs1 ^ rs2;

                3'b101: begin
                    if (r_item.instr_code[30] == 1'b0)
                        expected_result = rs1 >> rs2[4:0];
                    else
                        expected_result = $signed(rs1) >>> rs2[4:0];
                end

                3'b110: expected_result = rs1 | rs2;
                3'b111: expected_result = rs1 & rs2;
            endcase
        end
        else if (opcode == 7'b0010011) begin
            case (funct3)
                3'b000: expected_result = rs1 + imm_ext;
                3'b001: expected_result = rs1 << shamt;

                3'b010:
                    expected_result =
                    ($signed(rs1) < $signed(imm_ext)) ? 32'd1 : 32'd0;

                3'b011:
                    expected_result = (rs1 < imm_ext) ? 32'd1 : 32'd0;

                3'b100: expected_result = rs1 ^ imm_ext;

                3'b101: begin
                    if (r_item.instr_code[30] == 1'b0)
                        expected_result = rs1 >> shamt;
                    else
                        expected_result = $signed(rs1) >>> shamt;
                end

                3'b110: expected_result = rs1 | imm_ext;
                3'b111: expected_result = rs1 & imm_ext;
            endcase
        end
        else begin
            return;
        end

        if (r_item.bus_addr == expected_result) begin
            pass_cnt++;

            `uvm_info(
                "SCB",
                $sformatf(
                    "PASS rd=x%0d expected=%h actual=%h time=%0t",
                    rd, expected_result, r_item.bus_addr, r_item.sample_time
                ),
                UVM_HIGH
            )
        end
        else begin
            fail_cnt++;

            `uvm_error(
                "SCB",
                $sformatf(
                    "FAIL instr=%h opcode=%b funct3=%b bit30=%b rs1=x%0d(%h) rs2=x%0d(%h) rd=x%0d expected=%h actual=%h",
                    r_item.instr_code,
                    opcode,
                    funct3,
                    r_item.instr_code[30],
                    rs1_addr,
                    rs1,
                    rs2_addr,
                    rs2,
                    rd,
                    expected_result,
                    r_item.bus_addr
                )
            )
        end

        if (rd != 5'd0)
            rv32i_reg[rd] = expected_result;

        rv32i_reg[0] = 32'd0;
    endfunction

    virtual function void report_phase(uvm_phase phase);
        super.report_phase(phase);

        `uvm_info("SCB",
            $sformatf("R/I PASS count = %0d", pass_cnt),
            UVM_NONE)

        `uvm_info("SCB",
            $sformatf("R/I FAIL count = %0d", fail_cnt),
            UVM_NONE)
    endfunction

endclass


class rv32i_coverage extends uvm_subscriber #(rv32i_seq_item);

    `uvm_component_utils(rv32i_coverage)

    int instr_id;
    int edge_id;
    bit rd_x0;

    bit  edge_seen [1:11];
    time edge_time [1:11];

    covergroup instr_cg;
        option.per_instance = 1;

        cp_instr : coverpoint instr_id {
            bins ADD   = {0};
            bins SUB   = {1};
            bins SLL   = {2};
            bins SLT   = {3};
            bins SLTU  = {4};
            bins XOR_  = {5};
            bins SRL   = {6};
            bins SRA   = {7};
            bins OR_   = {8};
            bins AND_  = {9};

            bins ADDI  = {10};
            bins SLTI  = {11};
            bins SLTIU = {12};
            bins XORI  = {13};
            bins ORI   = {14};
            bins ANDI  = {15};
            bins SLLI  = {16};
            bins SRLI  = {17};
            bins SRAI  = {18};

            ignore_bins INVALID = {-1};
        }
    endgroup

    covergroup edge_cg;
        option.per_instance = 1;

        cp_edge : coverpoint edge_id {
            bins R_SHIFT_0  = {1};
            bins R_SHIFT_1  = {2};
            bins R_SHIFT_31 = {3};

            bins IMM_NEG2048 = {4};
            bins IMM_NEG1    = {5};
            bins IMM_0       = {6};
            bins IMM_1       = {7};
            bins IMM_2047    = {8};

            bins I_SHIFT_0  = {9};
            bins I_SHIFT_1  = {10};
            bins I_SHIFT_31 = {11};

            ignore_bins NORMAL = {0};
        }
    endgroup

    covergroup x0_cg;
        option.per_instance = 1;

        cp_rd_x0 : coverpoint rd_x0 {
            bins RD_X0 = {1};
            ignore_bins OTHER_RD = {0};
        }
    endgroup

    function new(string name = "rv32i_cov", uvm_component parent = null);
        super.new(name, parent);

        instr_cg = new();
        edge_cg  = new();
        x0_cg    = new();
    endfunction

    function int decode_instr(logic [31:0] instr);

        logic [6:0] opcode;
        logic [2:0] funct3;
        logic [6:0] funct7;

        opcode = instr[6:0];
        funct3 = instr[14:12];
        funct7 = instr[31:25];

        if (opcode == 7'b0110011) begin
            case (funct3)
                3'b000: begin
                    if (funct7 == 7'b0000000)
                        return 0;
                    else if (funct7 == 7'b0100000)
                        return 1;
                end

                3'b001:
                    if (funct7 == 7'b0000000)
                        return 2;

                3'b010:
                    if (funct7 == 7'b0000000)
                        return 3;

                3'b011:
                    if (funct7 == 7'b0000000)
                        return 4;

                3'b100:
                    if (funct7 == 7'b0000000)
                        return 5;

                3'b101: begin
                    if (funct7 == 7'b0000000)
                        return 6;
                    else if (funct7 == 7'b0100000)
                        return 7;
                end

                3'b110:
                    if (funct7 == 7'b0000000)
                        return 8;

                3'b111:
                    if (funct7 == 7'b0000000)
                        return 9;
            endcase
        end
        else if (opcode == 7'b0010011) begin
            case (funct3)
                3'b000: return 10;
                3'b010: return 11;
                3'b011: return 12;
                3'b100: return 13;
                3'b110: return 14;
                3'b111: return 15;

                3'b001:
                    if (funct7 == 7'b0000000)
                        return 16;

                3'b101: begin
                    if (funct7 == 7'b0000000)
                        return 17;
                    else if (funct7 == 7'b0100000)
                        return 18;
                end
            endcase
        end

        return -1;
    endfunction

    function int decode_edge(rv32i_seq_item t, int id);

        int signed imm;
        logic [4:0] shift_operand;

        if ((id == 2) || (id == 6) || (id == 7)) begin
            shift_operand = t.bus_wdata[4:0];

            case (shift_operand)
                5'd0:  return 1;
                5'd1:  return 2;
                5'd31: return 3;
                default: return 0;
            endcase
        end
        else if ((id >= 10) && (id <= 15)) begin
            imm = $signed(t.instr_code[31:20]);

            case (imm)
                -2048: return 4;
                -1:    return 5;
                0:     return 6;
                1:     return 7;
                2047:  return 8;
                default: return 0;
            endcase
        end
        else if ((id >= 16) && (id <= 18)) begin
            shift_operand = t.instr_code[24:20];

            case (shift_operand)
                5'd0:  return 9;
                5'd1:  return 10;
                5'd31: return 11;
                default: return 0;
            endcase
        end

        return 0;
    endfunction

    function string edge_name(int id);
        case (id)
            1:  return "R-Type Shift operand = 0";
            2:  return "R-Type Shift operand = 1";
            3:  return "R-Type Shift operand = 31";
            4:  return "I-Type Immediate = -2048";
            5:  return "I-Type Immediate = -1";
            6:  return "I-Type Immediate = 0";
            7:  return "I-Type Immediate = 1";
            8:  return "I-Type Immediate = 2047";
            9:  return "I-Type Shift amount = 0";
            10: return "I-Type Shift amount = 1";
            11: return "I-Type Shift amount = 31";
            default: return "UNKNOWN";
        endcase
    endfunction

    virtual function void write(rv32i_seq_item t);

        if (!t.rst_n)
            return;

        instr_id = decode_instr(t.instr_code);

        if (instr_id == -1)
            return;

        edge_id = decode_edge(t, instr_id);

        if ((edge_id != 0) && (!edge_seen[edge_id])) begin
            edge_seen[edge_id] = 1'b1;
            edge_time[edge_id] = t.sample_time;

            `uvm_info(
                "EDGE_HIT",
                $sformatf("%s first detected at %0t",
                    edge_name(edge_id), t.sample_time),
                UVM_LOW
            )
        end

        rd_x0 = (t.instr_code[11:7] == 5'd0);

        instr_cg.sample();
        edge_cg.sample();
        x0_cg.sample();
    endfunction

    virtual function void report_phase(uvm_phase phase);

        real overall_cov;

        super.report_phase(phase);

        overall_cov = (
            instr_cg.get_inst_coverage() +
            edge_cg.get_inst_coverage() +
            x0_cg.get_inst_coverage()
        ) / 3.0;

        `uvm_info("COV",
            "****************** Coverage Report ******************",
            UVM_NONE)

        `uvm_info("COV",
            $sformatf("Overall = %.1f%%", overall_cov),
            UVM_NONE)

        `uvm_info("COV",
            $sformatf("Instruction Coverage = %.1f%%",
                instr_cg.get_inst_coverage()),
            UVM_NONE)

        `uvm_info("COV",
            $sformatf("Edge Case Coverage = %.1f%%",
                edge_cg.get_inst_coverage()),
            UVM_NONE)

        `uvm_info("COV",
            $sformatf("x0 Coverage = %.1f%%",
                x0_cg.get_inst_coverage()),
            UVM_NONE)

        for (int i = 1; i <= 11; i++) begin
            if (edge_seen[i])
                `uvm_info("EDGE_TIME",
                    $sformatf("%s : FIRST HIT = %0t",
                        edge_name(i), edge_time[i]),
                    UVM_NONE)
            else
                `uvm_info("EDGE_TIME",
                    $sformatf("%s : NOT HIT", edge_name(i)),
                    UVM_NONE)
        end

        `uvm_info("COV",
            "*****************************************************",
            UVM_NONE)

    endfunction

endclass


class rv32i_environment extends uvm_env;

    `uvm_component_utils(rv32i_environment)

    rv32i_agent      agt;
    rv32i_scoreboard scb;
    rv32i_coverage   cov;

    function new(string name = "rv32i_env", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        agt = rv32i_agent::type_id::create("agt", this);
        scb = rv32i_scoreboard::type_id::create("scb", this);
        cov = rv32i_coverage::type_id::create("cov", this);
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);

        agt.mon.send.connect(scb.recv);
        agt.mon.send.connect(cov.analysis_export);
    endfunction

endclass

class rv32i_test extends uvm_test;

    `uvm_component_utils(rv32i_test)

    rv32i_sequence seq;
    rv32i_environment   env;

    function new(string name = "rv32i_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        seq = rv32i_sequence::type_id::create("seq");
        env = rv32i_environment::type_id::create("env", this);
    endfunction

    virtual task run_phase(uvm_phase phase);
        super.run_phase(phase);

        phase.raise_objection(this);

        seq.start(env.agt.sqr);

        phase.drop_objection(this);
    endtask

endclass


module tb_rv32i();

    logic clk = 1'b0;

    always #5
        clk = ~clk;

    rv32i_if r_if(clk);

    rv32i_cpu dut(
        .clk        (clk),
        .rst_n      (r_if.rst_n),
        .instr_code (r_if.instr_code),
        .bus_rdata  (r_if.bus_rdata),
        .ready      (r_if.ready),
        .instr_addr (r_if.instr_addr),
        .bus_addr   (r_if.bus_addr),
        .bus_wdata  (r_if.bus_wdata),
        .bus_we     (r_if.bus_we),
        .transfer   (r_if.transfer),
        .itype      (r_if.itype)
    );

    initial begin
        $timeformat(-9, 0, " ns", 10);
    end

    initial begin
        $fsdbDumpfile("wave.fsdb");
        $fsdbDumpvars(0, tb_rv32i);
    end

    initial begin
        uvm_config_db#(virtual rv32i_if)::set(
            null, "*", "r_if", r_if
        );

        run_test("rv32i_test");
    end

endmodule