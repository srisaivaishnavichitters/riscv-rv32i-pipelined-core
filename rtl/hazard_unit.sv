module hazard_unit (
    input  logic       idex_memread,
    input  logic [4:0] idex_rd,
    input  logic [4:0] ifid_rs1,
    input  logic [4:0] ifid_rs2,
    input  logic       ifid_uses_rs1,
    input  logic       ifid_uses_rs2,
    output logic       stall,
    input  logic       exmem_regwrite,
    input  logic       exmem_memread,
    input  logic [4:0] exmem_rd,
    input  logic       memwb_regwrite,
    input  logic [4:0] memwb_rd,
    input  logic [4:0] idex_rs1,
    input  logic [4:0] idex_rs2,
    output logic [1:0] forward_a,
    output logic [1:0] forward_b
);
    always_comb begin
        stall = idex_memread && (idex_rd != 5'd0) &&
                ((ifid_uses_rs1 && (idex_rd == ifid_rs1)) ||
                 (ifid_uses_rs2 && (idex_rd == ifid_rs2)));

        forward_a = 2'b00;
        forward_b = 2'b00;

        if (exmem_regwrite && !exmem_memread && (exmem_rd != 5'd0) && (exmem_rd == idex_rs1))
            forward_a = 2'b10;
        else if (memwb_regwrite && (memwb_rd != 5'd0) && (memwb_rd == idex_rs1))
            forward_a = 2'b01;

        if (exmem_regwrite && !exmem_memread && (exmem_rd != 5'd0) && (exmem_rd == idex_rs2))
            forward_b = 2'b10;
        else if (memwb_regwrite && (memwb_rd != 5'd0) && (memwb_rd == idex_rs2))
            forward_b = 2'b01;
    end
endmodule
