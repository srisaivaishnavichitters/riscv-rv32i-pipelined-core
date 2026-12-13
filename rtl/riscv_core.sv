module riscv_core (
    input  logic        clk,
    input  logic        reset,
    output logic [31:0] imem_addr,
    input  logic [31:0] imem_rdata,
    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_wdata,
    output logic [3:0]  dmem_wstrb,
    input  logic [31:0] dmem_rdata
);
    localparam logic [3:0] ALU_ADD  = 4'd0;
    localparam logic [3:0] ALU_SUB  = 4'd1;
    localparam logic [3:0] ALU_SLL  = 4'd2;
    localparam logic [3:0] ALU_SLT  = 4'd3;
    localparam logic [3:0] ALU_SLTU = 4'd4;
    localparam logic [3:0] ALU_XOR  = 4'd5;
    localparam logic [3:0] ALU_SRL  = 4'd6;
    localparam logic [3:0] ALU_SRA  = 4'd7;
    localparam logic [3:0] ALU_OR   = 4'd8;
    localparam logic [3:0] ALU_AND  = 4'd9;

    logic [31:0] registers [0:31];
    logic [31:0] pc;

    logic [31:0] ifid_pc, ifid_instr;
    logic [31:0] idex_pc, idex_pc4, idex_rs1_value, idex_rs2_value, idex_imm;
    logic [4:0] idex_rs1, idex_rs2, idex_rd;
    logic [2:0] idex_funct3;
    logic [3:0] idex_alu_control;
    logic idex_regwrite, idex_memread, idex_memwrite, idex_alusrc;
    logic idex_operand_a_pc, idex_operand_a_zero, idex_branch, idex_jump, idex_jalr;
    logic [1:0] idex_wb_sel;

    logic [31:0] exmem_pc4, exmem_alu_result, exmem_store_data;
    logic [4:0] exmem_rd;
    logic [2:0] exmem_funct3;
    logic exmem_regwrite, exmem_memread, exmem_memwrite;
    logic [1:0] exmem_wb_sel;

    logic [31:0] memwb_pc4, memwb_alu_result, memwb_load_data;
    logic [4:0] memwb_rd;
    logic memwb_regwrite;
    logic [1:0] memwb_wb_sel;

    logic [31:0] wb_value;
    logic [4:0] id_rs1, id_rs2, id_rd;
    logic [31:0] id_rs1_value, id_rs2_value, id_imm;
    logic [3:0] id_alu_control;
    logic [2:0] id_funct3;
    logic id_regwrite, id_memread, id_memwrite, id_alusrc;
    logic id_operand_a_pc, id_operand_a_zero, id_branch, id_jump, id_jalr;
    logic [1:0] id_wb_sel;
    logic id_uses_rs1, id_uses_rs2;

    logic stall, redirect;
    logic [1:0] forward_a, forward_b;
    logic [31:0] ex_rs1_value, ex_rs2_value, ex_alu_a, ex_alu_b, exmem_forward_value;
    logic [31:0] ex_alu_result, ex_store_data, ex_redirect_target;
    logic ex_branch_taken;
    logic [31:0] mem_load_value, shifted_load_data;
    logic [31:0] id_next_pc;

    assign imem_addr = pc;
    assign dmem_addr = exmem_alu_result;
    assign dmem_wdata = exmem_store_data << (8 * exmem_alu_result[1:0]);
    assign dmem_wstrb = (exmem_memwrite) ? store_strobes(exmem_funct3, exmem_alu_result[1:0]) : 4'b0000;

    function automatic logic [3:0] store_strobes(input logic [2:0] funct3, input logic [1:0] byte_offset);
        case (funct3)
            3'b000: store_strobes = 4'b0001 << byte_offset;
            3'b001: store_strobes = 4'b0011 << byte_offset;
            3'b010: store_strobes = 4'b1111;
            default: store_strobes = 4'b0000;
        endcase
    endfunction

    always_comb begin
        id_rs1 = ifid_instr[19:15];
        id_rs2 = ifid_instr[24:20];
        id_rd = ifid_instr[11:7];
        id_funct3 = ifid_instr[14:12];
        id_imm = 32'b0;
        id_alu_control = ALU_ADD;
        id_regwrite = 1'b0;
        id_memread = 1'b0;
        id_memwrite = 1'b0;
        id_alusrc = 1'b0;
        id_operand_a_pc = 1'b0;
        id_operand_a_zero = 1'b0;
        id_branch = 1'b0;
        id_jump = 1'b0;
        id_jalr = 1'b0;
        id_wb_sel = 2'd0;
        id_uses_rs1 = 1'b0;
        id_uses_rs2 = 1'b0;

        case (ifid_instr[6:0])
            7'b0110011: begin
                id_regwrite = 1'b1;
                id_uses_rs1 = 1'b1;
                id_uses_rs2 = 1'b1;
                case (ifid_instr[14:12])
                    3'b000: id_alu_control = ifid_instr[30] ? ALU_SUB : ALU_ADD;
                    3'b001: id_alu_control = ALU_SLL;
                    3'b010: id_alu_control = ALU_SLT;
                    3'b011: id_alu_control = ALU_SLTU;
                    3'b100: id_alu_control = ALU_XOR;
                    3'b101: id_alu_control = ifid_instr[30] ? ALU_SRA : ALU_SRL;
                    3'b110: id_alu_control = ALU_OR;
                    3'b111: id_alu_control = ALU_AND;
                endcase
            end
            7'b0010011: begin
                id_regwrite = 1'b1;
                id_alusrc = 1'b1;
                id_uses_rs1 = 1'b1;
                id_imm = {{20{ifid_instr[31]}}, ifid_instr[31:20]};
                case (ifid_instr[14:12])
                    3'b000: id_alu_control = ALU_ADD;
                    3'b010: id_alu_control = ALU_SLT;
                    3'b011: id_alu_control = ALU_SLTU;
                    3'b100: id_alu_control = ALU_XOR;
                    3'b110: id_alu_control = ALU_OR;
                    3'b111: id_alu_control = ALU_AND;
                    3'b001: begin
                        id_alu_control = ALU_SLL;
                        id_imm = {27'b0, ifid_instr[24:20]};
                    end
                    3'b101: begin
                        id_alu_control = ifid_instr[30] ? ALU_SRA : ALU_SRL;
                        id_imm = {27'b0, ifid_instr[24:20]};
                    end
                endcase
            end
            7'b0000011: begin
                id_regwrite = 1'b1;
                id_memread = 1'b1;
                id_alusrc = 1'b1;
                id_wb_sel = 2'd1;
                id_uses_rs1 = 1'b1;
                id_imm = {{20{ifid_instr[31]}}, ifid_instr[31:20]};
            end
            7'b0100011: begin
                id_memwrite = 1'b1;
                id_alusrc = 1'b1;
                id_uses_rs1 = 1'b1;
                id_uses_rs2 = 1'b1;
                id_imm = {{20{ifid_instr[31]}}, ifid_instr[31:25], ifid_instr[11:7]};
            end
            7'b1100011: begin
                id_branch = 1'b1;
                id_uses_rs1 = 1'b1;
                id_uses_rs2 = 1'b1;
                id_imm = {{19{ifid_instr[31]}}, ifid_instr[31], ifid_instr[7],
                          ifid_instr[30:25], ifid_instr[11:8], 1'b0};
            end
            7'b1101111: begin
                id_regwrite = 1'b1;
                id_jump = 1'b1;
                id_wb_sel = 2'd2;
                id_imm = {{11{ifid_instr[31]}}, ifid_instr[31], ifid_instr[19:12],
                          ifid_instr[20], ifid_instr[30:21], 1'b0};
            end
            7'b1100111: begin
                id_regwrite = 1'b1;
                id_jump = 1'b1;
                id_jalr = 1'b1;
                id_wb_sel = 2'd2;
                id_alusrc = 1'b1;
                id_uses_rs1 = 1'b1;
                id_imm = {{20{ifid_instr[31]}}, ifid_instr[31:20]};
            end
            7'b0110111: begin
                id_regwrite = 1'b1;
                id_alusrc = 1'b1;
                id_operand_a_zero = 1'b1;
                id_imm = {ifid_instr[31:12], 12'b0};
            end
            7'b0010111: begin
                id_regwrite = 1'b1;
                id_alusrc = 1'b1;
                id_operand_a_pc = 1'b1;
                id_imm = {ifid_instr[31:12], 12'b0};
            end
            default: begin end
        endcase

        id_rs1_value = (memwb_regwrite && (memwb_rd != 5'd0) && (memwb_rd == id_rs1))
                     ? wb_value : registers[id_rs1];
        id_rs2_value = (memwb_regwrite && (memwb_rd != 5'd0) && (memwb_rd == id_rs2))
                     ? wb_value : registers[id_rs2];
    end

    hazard_unit hazards (
        .idex_memread(idex_memread),
        .idex_rd(idex_rd),
        .ifid_rs1(id_rs1),
        .ifid_rs2(id_rs2),
        .ifid_uses_rs1(id_uses_rs1),
        .ifid_uses_rs2(id_uses_rs2),
        .stall(stall),
        .exmem_regwrite(exmem_regwrite),
        .exmem_memread(exmem_memread),
        .exmem_rd(exmem_rd),
        .memwb_regwrite(memwb_regwrite),
        .memwb_rd(memwb_rd),
        .idex_rs1(idex_rs1),
        .idex_rs2(idex_rs2),
        .forward_a(forward_a),
        .forward_b(forward_b)
    );

    always_comb begin
        exmem_forward_value = (exmem_wb_sel == 2'd2) ? exmem_pc4 : exmem_alu_result;
        case (forward_a)
            2'b10: ex_rs1_value = exmem_forward_value;
            2'b01: ex_rs1_value = wb_value;
            default: ex_rs1_value = idex_rs1_value;
        endcase
        case (forward_b)
            2'b10: ex_rs2_value = exmem_forward_value;
            2'b01: ex_rs2_value = wb_value;
            default: ex_rs2_value = idex_rs2_value;
        endcase

        if (idex_operand_a_zero)
            ex_alu_a = 32'b0;
        else if (idex_operand_a_pc)
            ex_alu_a = idex_pc;
        else
            ex_alu_a = ex_rs1_value;
        if (idex_alusrc)
            ex_alu_b = idex_imm;
        else
            ex_alu_b = ex_rs2_value;
        ex_store_data = ex_rs2_value;

        case (idex_alu_control)
            ALU_ADD:  ex_alu_result = ex_alu_a + ex_alu_b;
            ALU_SUB:  ex_alu_result = ex_alu_a - ex_alu_b;
            ALU_SLL:  ex_alu_result = ex_alu_a << ex_alu_b[4:0];
            ALU_SLT:  ex_alu_result = ($signed(ex_alu_a) < $signed(ex_alu_b)) ? 32'd1 : 32'd0;
            ALU_SLTU: ex_alu_result = (ex_alu_a < ex_alu_b) ? 32'd1 : 32'd0;
            ALU_XOR:  ex_alu_result = ex_alu_a ^ ex_alu_b;
            ALU_SRL:  ex_alu_result = ex_alu_a >> ex_alu_b[4:0];
            ALU_SRA:  ex_alu_result = $signed(ex_alu_a) >>> ex_alu_b[4:0];
            ALU_OR:   ex_alu_result = ex_alu_a | ex_alu_b;
            ALU_AND:  ex_alu_result = ex_alu_a & ex_alu_b;
            default:  ex_alu_result = ex_alu_a + ex_alu_b;
        endcase

        ex_branch_taken = 1'b0;
        if (idex_branch) begin
            case (idex_funct3)
                3'b000: ex_branch_taken = (ex_rs1_value == ex_rs2_value);
                3'b001: ex_branch_taken = (ex_rs1_value != ex_rs2_value);
                3'b100: ex_branch_taken = ($signed(ex_rs1_value) < $signed(ex_rs2_value));
                3'b101: ex_branch_taken = ($signed(ex_rs1_value) >= $signed(ex_rs2_value));
                3'b110: ex_branch_taken = (ex_rs1_value < ex_rs2_value);
                3'b111: ex_branch_taken = (ex_rs1_value >= ex_rs2_value);
                default: ex_branch_taken = 1'b0;
            endcase
        end
        ex_redirect_target = idex_pc + idex_imm;
        if (idex_jalr)
            ex_redirect_target = (ex_rs1_value + idex_imm) & 32'hffff_fffe;
        redirect = idex_jump || (idex_branch && ex_branch_taken);

        shifted_load_data = dmem_rdata >> (8 * exmem_alu_result[1:0]);
        case (exmem_funct3)
            3'b000: mem_load_value = {{24{shifted_load_data[7]}}, shifted_load_data[7:0]};
            3'b001: mem_load_value = {{16{shifted_load_data[15]}}, shifted_load_data[15:0]};
            3'b010: mem_load_value = dmem_rdata;
            3'b100: mem_load_value = {24'b0, shifted_load_data[7:0]};
            3'b101: mem_load_value = {16'b0, shifted_load_data[15:0]};
            default: mem_load_value = dmem_rdata;
        endcase
    end

    always_comb begin
        case (memwb_wb_sel)
            2'd1: wb_value = memwb_load_data;
            2'd2: wb_value = memwb_pc4;
            default: wb_value = memwb_alu_result;
        endcase
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            pc <= 32'b0;
            ifid_pc <= 32'b0;
            ifid_instr <= 32'h0000_0013;
            idex_pc <= 32'b0;
            idex_pc4 <= 32'b0;
            idex_rs1_value <= 32'b0;
            idex_rs2_value <= 32'b0;
            idex_imm <= 32'b0;
            idex_rs1 <= 5'b0;
            idex_rs2 <= 5'b0;
            idex_rd <= 5'b0;
            idex_funct3 <= 3'b0;
            idex_alu_control <= ALU_ADD;
            idex_regwrite <= 1'b0;
            idex_memread <= 1'b0;
            idex_memwrite <= 1'b0;
            idex_alusrc <= 1'b0;
            idex_operand_a_pc <= 1'b0;
            idex_operand_a_zero <= 1'b0;
            idex_branch <= 1'b0;
            idex_jump <= 1'b0;
            idex_jalr <= 1'b0;
            idex_wb_sel <= 2'b0;
            exmem_pc4 <= 32'b0;
            exmem_alu_result <= 32'b0;
            exmem_store_data <= 32'b0;
            exmem_rd <= 5'b0;
            exmem_funct3 <= 3'b0;
            exmem_regwrite <= 1'b0;
            exmem_memread <= 1'b0;
            exmem_memwrite <= 1'b0;
            exmem_wb_sel <= 2'b0;
            memwb_pc4 <= 32'b0;
            memwb_alu_result <= 32'b0;
            memwb_load_data <= 32'b0;
            memwb_rd <= 5'b0;
            memwb_regwrite <= 1'b0;
            memwb_wb_sel <= 2'b0;
            for (integer i = 0; i < 32; i = i + 1)
                registers[i] <= 32'b0;
        end else begin
            if (memwb_regwrite && (memwb_rd != 5'd0))
                registers[memwb_rd] <= wb_value;
            registers[0] <= 32'b0;

            if (redirect)
                pc <= ex_redirect_target;
            else if (!stall)
                pc <= pc + 32'd4;

            if (redirect) begin
                ifid_pc <= 32'b0;
                ifid_instr <= 32'h0000_0013;
            end else if (!stall) begin
                ifid_pc <= pc;
                ifid_instr <= imem_rdata;
            end

            if (redirect || stall) begin
                idex_pc <= 32'b0;
                idex_pc4 <= 32'b0;
                idex_rs1_value <= 32'b0;
                idex_rs2_value <= 32'b0;
                idex_imm <= 32'b0;
                idex_rs1 <= 5'b0;
                idex_rs2 <= 5'b0;
                idex_rd <= 5'b0;
                idex_funct3 <= 3'b0;
                idex_alu_control <= ALU_ADD;
                idex_regwrite <= 1'b0;
                idex_memread <= 1'b0;
                idex_memwrite <= 1'b0;
                idex_alusrc <= 1'b0;
                idex_operand_a_pc <= 1'b0;
                idex_operand_a_zero <= 1'b0;
                idex_branch <= 1'b0;
                idex_jump <= 1'b0;
                idex_jalr <= 1'b0;
                idex_wb_sel <= 2'b0;
            end else begin
                idex_pc <= ifid_pc;
                idex_pc4 <= ifid_pc + 32'd4;
                idex_rs1_value <= id_rs1_value;
                idex_rs2_value <= id_rs2_value;
                idex_imm <= id_imm;
                idex_rs1 <= id_rs1;
                idex_rs2 <= id_rs2;
                idex_rd <= id_rd;
                idex_funct3 <= id_funct3;
                idex_alu_control <= id_alu_control;
                idex_regwrite <= id_regwrite;
                idex_memread <= id_memread;
                idex_memwrite <= id_memwrite;
                idex_alusrc <= id_alusrc;
                idex_operand_a_pc <= id_operand_a_pc;
                idex_operand_a_zero <= id_operand_a_zero;
                idex_branch <= id_branch;
                idex_jump <= id_jump;
                idex_jalr <= id_jalr;
                idex_wb_sel <= id_wb_sel;
            end

            exmem_pc4 <= idex_pc4;
            exmem_alu_result <= ex_alu_result;
            exmem_store_data <= ex_store_data;
            exmem_rd <= idex_rd;
            exmem_funct3 <= idex_funct3;
            exmem_regwrite <= idex_regwrite;
            exmem_memread <= idex_memread;
            exmem_memwrite <= idex_memwrite;
            exmem_wb_sel <= idex_wb_sel;

            memwb_pc4 <= exmem_pc4;
            memwb_alu_result <= exmem_alu_result;
            memwb_load_data <= mem_load_value;
            memwb_rd <= exmem_rd;
            memwb_regwrite <= exmem_regwrite;
            memwb_wb_sel <= exmem_wb_sel;
        end
    end
endmodule
