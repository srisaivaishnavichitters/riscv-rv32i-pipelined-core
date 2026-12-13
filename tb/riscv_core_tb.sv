module riscv_core_tb;
    logic clk = 1'b0;
    logic reset = 1'b1;
    logic [31:0] imem_addr;
    logic [31:0] imem_rdata;
    logic [31:0] dmem_addr;
    logic [31:0] dmem_wdata;
    logic [3:0] dmem_wstrb;
    logic [31:0] dmem_rdata;
    logic [31:0] imem [0:63];
    logic [31:0] dmem [0:63];
    integer cycle;

    always #5 clk = ~clk;
    assign imem_rdata = imem[imem_addr[7:2]];
    assign dmem_rdata = dmem[dmem_addr[7:2]];

    riscv_core dut (
        .clk(clk),
        .reset(reset),
        .imem_addr(imem_addr),
        .imem_rdata(imem_rdata),
        .dmem_addr(dmem_addr),
        .dmem_wdata(dmem_wdata),
        .dmem_wstrb(dmem_wstrb),
        .dmem_rdata(dmem_rdata)
    );

    function automatic [31:0] enc_i(input integer imm, input integer rs1,
                                    input integer funct3, input integer rd,
                                    input integer opcode);
        enc_i = {imm[11:0], rs1[4:0], funct3[2:0], rd[4:0], opcode[6:0]};
    endfunction

    function automatic [31:0] enc_r(input integer funct7, input integer rs2,
                                    input integer rs1, input integer funct3,
                                    input integer rd, input integer opcode);
        enc_r = {funct7[6:0], rs2[4:0], rs1[4:0], funct3[2:0], rd[4:0], opcode[6:0]};
    endfunction

    function automatic [31:0] enc_s(input integer imm, input integer rs2,
                                    input integer rs1, input integer funct3,
                                    input integer opcode);
        enc_s = {imm[11:5], rs2[4:0], rs1[4:0], funct3[2:0], imm[4:0], opcode[6:0]};
    endfunction

    function automatic [31:0] enc_b(input integer imm, input integer rs2,
                                    input integer rs1, input integer funct3,
                                    input integer opcode);
        enc_b = {imm[12], imm[10:5], rs2[4:0], rs1[4:0], funct3[2:0],
                 imm[4:1], imm[11], opcode[6:0]};
    endfunction

    function automatic [31:0] enc_j(input integer imm, input integer rd, input integer opcode);
        enc_j = {imm[20], imm[10:1], imm[11], imm[19:12], rd[4:0], opcode[6:0]};
    endfunction

    integer i, byte_index;
    initial begin
        for (i = 0; i < 64; i = i + 1) begin
            imem[i] = 32'h0000_0013;
            dmem[i] = 32'b0;
        end

        imem[0]  = enc_i(5, 0, 0, 1, 7'h13);          // addi x1, x0, 5
        imem[1]  = enc_i(7, 0, 0, 2, 7'h13);          // addi x2, x0, 7
        imem[2]  = enc_r(0, 2, 1, 0, 3, 7'h33);       // add x3, x1, x2
        imem[3]  = enc_s(0, 3, 0, 2, 7'h23);          // sw x3, 0(x0)
        imem[4]  = enc_i(0, 0, 2, 4, 7'h03);           // lw x4, 0(x0)
        imem[5]  = enc_i(1, 4, 0, 5, 7'h13);           // addi x5, x4, 1
        imem[6]  = enc_s(4, 5, 0, 2, 7'h23);           // sw x5, 4(x0)
        imem[7]  = enc_i(13, 0, 0, 7, 7'h13);          // addi x7, x0, 13
        imem[8]  = enc_b(8, 7, 5, 0, 7'h63);           // beq x5, x7, +8
        imem[9]  = enc_i(99, 0, 0, 6, 7'h13);          // flushed
        imem[10] = enc_i(42, 0, 0, 6, 7'h13);          // addi x6, x0, 42
        imem[11] = enc_s(8, 6, 0, 2, 7'h23);            // sw x6, 8(x0)
        imem[12] = {20'h12345, 5'd8, 7'h37};           // lui x8, 0x12345
        imem[13] = enc_s(12, 8, 0, 2, 7'h23);          // sw x8, 12(x0)
        imem[14] = enc_j(8, 9, 7'h6f);                 // jal x9, +8
        imem[15] = enc_i(99, 0, 0, 10, 7'h13);         // flushed
        imem[16] = enc_i(0, 9, 0, 10, 7'h13);          // addi x10, x9, 0
        imem[17] = enc_s(16, 10, 0, 2, 7'h23);          // sw x10, 16(x0)
        imem[18] = enc_j(0, 0, 7'h6f);                 // jal x0, 0

        repeat (3) @(posedge clk);
        reset = 1'b0;
        for (cycle = 0; cycle < 80; cycle = cycle + 1)
            @(posedge clk);

        if (dmem[0] !== 32'd12)
            $fatal(1, "forwarded add/store failed: dmem[0]=%0d", dmem[0]);
        if (dmem[1] !== 32'd13)
            $fatal(1, "load-use stall failed: dmem[1]=%0d", dmem[1]);
        if (dmem[2] !== 32'd42)
            $fatal(1, "taken-branch flush failed: dmem[2]=%0d", dmem[2]);
        if (dmem[3] !== 32'h1234_5000)
            $fatal(1, "LUI result failed: dmem[3]=%h", dmem[3]);
        if (dmem[4] !== 32'd60)
            $fatal(1, "JAL link forwarding failed: dmem[4]=%0d", dmem[4]);

        $display("PASS: forwarding, load-use stall, branch flush, LUI, and JAL link");
        $finish;
    end

    always @(posedge clk) begin
        if (!reset) begin
            for (byte_index = 0; byte_index < 4; byte_index = byte_index + 1)
                if (dmem_wstrb[byte_index])
                    dmem[dmem_addr[7:2]][8*byte_index +: 8] <= dmem_wdata[8*byte_index +: 8];
        end
    end
endmodule
