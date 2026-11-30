
`timescale 1ns / 1ps
`default_nettype none
`include "rv16_defs.vh"

module tb_intc;

    reg clk;
    reg rst;

    // --------------------------------------------------
    // DUT inputs
    // --------------------------------------------------
    reg req;
    reg we;
    reg [15:0] addr;
    reg [15:0] wdata;
    reg [1:0] be;
    reg [7:0] irq_src;

    wire [15:0] rdata;
    wire ready;
    wire irq_ext;

    localparam PENDING = 16'h8300;
    localparam ENABLE  = 16'h8302;
    localparam TRIGGER = 16'h8304;
    localparam CLAIM   = 16'h8306;

    integer error_count;

    intc dut (
        .clk(clk),
        .rst(rst),
        .req(req),
        .we(we),
        .addr(addr),
        .wdata(wdata),
        .be(be),
        .rdata(rdata),
        .ready(ready),
        .irq_src(irq_src),
        .irq_ext(irq_ext)
    );
    wire [31:0] bc_err;
    bus_checker #(.NAME("intc")) chk (.clk(clk), .rst(rst), .req(req), .we(we), .addr(addr),
        .wdata(wdata), .be(be), .rdata(rdata), .ready(ready), .err(1'b0), .error_count(bc_err));
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    task cycle;
    begin
        @(posedge clk);
        #1;
    end
    endtask

    task write_reg;
        input [15:0] reg_addr;
        input [15:0] data;
    begin
        @(negedge clk);
        req   = 1'b1;
        we    = 1'b1;
        addr  = reg_addr;
        wdata = data;
        be    = 2'b11;

        #1;
        if (ready !== 1'b1) begin
            $display("ERROR: READY not asserted during write");
            error_count = error_count + 1;
        end

        cycle;

        @(negedge clk);
        req = 1'b0;
        we  = 1'b0;
        be  = 2'b00;
    end
    endtask

    task check_read;
        input [15:0] reg_addr;
        input [15:0] expected;
    begin
        @(negedge clk);
        req  = 1'b1;
        we   = 1'b0;
        addr = reg_addr;
        be   = 2'b11;

        #1;

        if (ready !== 1'b1) begin
            $display("ERROR: READY not asserted during read");
            error_count = error_count + 1;
        end

        if (rdata !== expected) begin
            $display("ERROR: Read at %h | Expected: %h | Got: %h",
                     reg_addr, expected, rdata);
            error_count = error_count + 1;
        end

        @(negedge clk);
        req = 1'b0;
        be  = 2'b00;
    end
    endtask

    task check_irq;
        input expected;
    begin
        #1;
        if (irq_ext !== expected) begin
            $display("ERROR: irq_ext | Expected: %b | Got: %b",
                     expected, irq_ext);
            error_count = error_count + 1;
        end
    end
    endtask

    initial begin
        $dumpfile("tb_intc.vcd");
        $dumpvars(0, tb_intc);

        clk = 1'b0;
        rst = 1'b1;
        req = 1'b0;
        we = 1'b0;
        addr = 16'h0000;
        wdata = 16'h0000;
        be = 2'b00;
        irq_src = 8'h00;
        error_count = 0;

        cycle;
        cycle;

        rst = 1'b0;
        cycle;

        check_read(PENDING, 16'h0000);
        check_read(ENABLE,  16'h0000);
        check_read(TRIGGER, 16'h0000);
        check_read(CLAIM,   16'h0000);

        $display("T20-5: Level-triggered interrupt test");

        write_reg(TRIGGER, 16'h0000);
        write_reg(ENABLE,  16'h0001);
//        $display("after configurtion: trigger=%b enable=%b src_d=%b", dut.trigger, dut.enable, dut.src_d);
        
        irq_src = 8'b00000001;
        cycle;
//        $display("After first edge: src=%b src_d=%b edge_rise=%b edge_pend=%b pending=%b pend_en=%b irq_ext=%b",
//         irq_src, dut.src_d, dut.edge_rise, dut.edge_pend,
//         dut.pending, dut.pend_en, irq_ext);
//        check_irq(1'b0);
//        cycle;
        check_irq(1'b1);
        check_read(PENDING, 16'h0001);

        irq_src = 8'b00000000;
//        cycle;
//        check_irq(1'b1);
        cycle;
        check_irq(1'b0);
        check_read(PENDING, 16'h0000);

        write_reg(ENABLE, 16'h0000);
        irq_src = 8'b00000001;
        cycle;
        cycle;
        check_irq(1'b0);
        check_read(PENDING, 16'h0001);

        irq_src = 8'b00000000;
        cycle;
        cycle;

        $display("T20-6: Edge-triggered interrupt test");

        write_reg(TRIGGER, 16'h0001);
        write_reg(ENABLE,  16'h0001);

        irq_src = 8'b00000001;
        cycle;
        cycle;
        check_read(PENDING, 16'h0001);
        check_irq(1'b1);

        irq_src = 8'b00000000;
        cycle;
        cycle;
        check_read(PENDING, 16'h0001);
        check_irq(1'b1);

        write_reg(PENDING, 16'h0001);
        check_read(PENDING, 16'h0000);
        cycle;
        check_irq(1'b0);

        irq_src = 8'b00000001;
        cycle;
        cycle;

        write_reg(PENDING, 16'h0001);
        check_read(PENDING, 16'h0000);
        check_irq(1'b0);
        irq_src = 8'b00000000;
        cycle;
        cycle;
        @(negedge clk);
        irq_src = 8'b00000001;           // 0 -> 1 edge seeen at next postedge
        req   = 1'b1;                    
        we    = 1'b1;
        addr  = PENDING;
        wdata = 16'h0001;
        be    = 2'b11;
        cycle;
        @(negedge clk);
        req = 1'b0;
        we  = 1'b0;
        be  = 2'b00;
        check_read(PENDING, 16'h0001);   // set wins over clear
        check_irq(1'b1);

        irq_src = 8'b00000000;
        cycle;
        cycle;

        write_reg(PENDING, 16'h0001);
        check_read(PENDING, 16'h0000);

        write_reg(TRIGGER, 16'h0000);
        irq_src = 8'b00000001;
        cycle;
        cycle;
        check_read(PENDING, 16'h0001);

        write_reg(PENDING, 16'h0001);
        check_read(PENDING, 16'h0001);

        irq_src = 8'b00000000;
        cycle;
        cycle;
        check_read(PENDING, 16'h0000);

        $display("T20-7: CLAIM priority test");

        write_reg(TRIGGER, 16'h0000);
        write_reg(ENABLE,  16'h0007);

        irq_src = 8'b00000111;
        cycle;
        cycle;
        check_read(CLAIM, 16'h0001);

        irq_src = 8'b00000110;
        cycle;
        check_read(CLAIM, 16'h0002);

        irq_src = 8'b00000100;
        cycle;
        check_read(CLAIM, 16'h0003);

        irq_src = 8'b00000000;
        cycle;
        check_read(CLAIM, 16'h0000);

        $display("CLAIM read-only test");

        write_reg(TRIGGER, 16'h0001);
        irq_src = 8'b00000001;
        cycle;
        cycle;

        write_reg(CLAIM, 16'h0000);
        check_read(PENDING, 16'h0001);

        irq_src = 8'b00000000;
        cycle;
        cycle;

        $display("Byte-enable test");

        write_reg(TRIGGER, 16'h0000);
        write_reg(ENABLE, 16'h0000);

        @(negedge clk);
        req   = 1'b1;
        we    = 1'b1;
        addr  = ENABLE + 16'd1;
        wdata = 16'h0101;
        be    = 2'b10;
        cycle;

        @(negedge clk);
        req = 1'b0;
        we  = 1'b0;
        be  = 2'b00;

        check_read(ENABLE, 16'h0000);

        $display("Unmapped address test");
        check_read(16'h8310, 16'h0000);
       $display("T20-8: bus_checker on intc slave port");
        chk.report;
        error_count = error_count + bc_err;
        if (error_count == 0)
            $display("PASS");
        else
            $display("FAIL: %0d ERRORS DETECTED", error_count);

        $finish;
    end

endmodule

`default_nettype wire
