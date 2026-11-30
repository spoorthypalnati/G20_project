
`timescale 1ns / 1ps

module tb_timer;

    reg clk, rst, req, we;
    reg [15:0] addr, wdata;
    reg [1:0] be;

    wire [15:0] rdata;
    wire ready, irq_timer, tick;

    reg [15:0] temp;
    integer errors = 0;

    timer dut (
        .clk(clk), .rst(rst),
        .req(req), .we(we),
        .addr(addr), .wdata(wdata), .be(be),
        .rdata(rdata), .ready(ready),
        .irq_timer(irq_timer), .tick(tick)
    );
    wire [31:0] bc_err;
    bus_checker #(.NAME("timer")) chk (.clk(clk), .rst(rst), .req(req), .we(we), .addr(addr),
        .wdata(wdata), .be(be), .rdata(rdata), .ready(ready), .err(1'b0), .error_count(bc_err));
    always #5 clk = ~clk;
    //T20-8(partial): ready must equal req on every cycle
    always@(posedge clk)
        if(ready !== req) begin
            $display("ERROR: T20-8 ready (%b) != req(%b)", ready, req);
            errors = errors +1;
        end
    task write_reg(input [15:0] a, input [15:0] d,
                   input [1:0] b);
        begin
            @(negedge clk);
            req = 1; we = 1;
            addr  = (b == 2'b10) ? (a | 16'h0001) : a;  // uppper byte lane = odd adress..
            wdata = (b == 2'b11) ? d :      // byte writes: replicates the byte
                    (b == 2'b10) ? {d[15:8], d[15:8]} : {d[7:0], d[7:0]};
            be = b;
            @(posedge clk);
            #1 req = 0; we = 0;
        end
    endtask

    task read_reg(input [15:0] a, output [15:0] d);
        begin
            @(negedge clk);
            req = 1; we = 0; addr = a; be = 2'b11;
            #1 d = rdata;
            @(posedge clk);
            #1 req = 0;
        end
    endtask

    task check(input [15:0] actual, input [15:0] expected,
               input [100*8:1] name);
        begin
            if (actual !== expected) begin
                $display("ERROR: %0s Expected=%h Actual=%h",
                         name, expected, actual);
                errors = errors + 1;
            end
            
        end
    endtask

    initial begin
        $dumpfile("tb_timer.vcd");
        $dumpvars(0, tb_timer);
        
        clk = 0; rst = 1;
        req = 0; we = 0;
        addr = 0; wdata = 0; be = 2'b11;

        #20 rst = 0;

         $display("T20-1: Reset and byte enable tests");
        read_reg(16'h8200, temp);
        check(temp, 16'h0000, "MTIME reset");

        read_reg(16'h8204, temp);
        check(temp, 16'hFFFF, "MTIMECMP reset");
       read_reg(16'h8206, temp);
        check(temp, 16'hFFFF, "MTIMECMP_HI reset");

        read_reg(16'h8208, temp);
        check(temp, 16'd49, "PRESCALE reset");

        read_reg(16'h820A, temp);
        check(temp, 16'd1, "CTRL reset");

        write_reg(16'h8208, 16'h1234, 2'b01);
        read_reg(16'h8208, temp);
        check(temp, 16'h0034, "Lower byte enable");

        write_reg(16'h8208, 16'hAB00, 2'b10);
        read_reg(16'h8208, temp);
        check(temp, 16'hAB34, "Upper byte enable");

        $display(" T20-2: Consistent 32-bit read");
        write_reg(16'h820A, 16'h0000, 2'b01);
        write_reg(16'h8208, 16'h0000, 2'b11);
        write_reg(16'h8200, 16'hFFFF, 2'b11);
        write_reg(16'h8202, 16'h0000, 2'b11);

        read_reg(16'h8200, temp);
        check(temp, 16'hFFFF, "Low half before carry");

        write_reg(16'h820A, 16'h0001, 2'b01);
        @(posedge clk);
        #1;

        read_reg(16'h8202, temp);
        check(temp, 16'h0000, "Shadow high half");
        write_reg(16'h820A, 16'h0000, 2'b01);
        
        
        read_reg(16'h8200, temp);
        check(temp, dut.mtime[15:0], "Low half after carry");
        check({13'd0, temp[15:3]}, 16'd0, "Low Half wrappped (below 8)");

        read_reg(16'h8202, temp);
        check(temp, 16'h0001, "High half after carry");
    // shadow must keep the high half captured by the MTIME_LO read, even if the counter carries later
        write_reg(16'h820A, 16'h0000, 2'b01);
        write_reg(16'h8208, 16'd0, 2'b11);
        write_reg(16'h8200, 16'hFFFF, 2'b11);
        write_reg(16'h8202, 16'h0000, 2'b11); // mtime = 0x0000FFFF
        read_reg(16'h8200, temp); // latches shadow = 0x0000
        check(temp, 16'hFFFF, "LO read before carry");
        write_reg(16'h820A, 16'h0001, 2'b01);      // 
        repeat(5) @(posedge clk);
        #1;
        read_reg(16'h8202, temp);
        check(temp, 16'h0000, "Shadow stays old after carry");

        $display(" T20-3: Prescaler tests");
        write_reg(16'h820A, 16'h0000, 2'b01);
        write_reg(16'h8200, 16'h0000, 2'b11);

        write_reg(16'h8208, 16'd0, 2'b11);
        write_reg(16'h820A, 16'h0001, 2'b01);
        repeat(4) @(posedge clk);
        #1;
        check(dut.mtime[15:0], 16'd4, "Prescale 0");

        write_reg(16'h820A, 16'h0000, 2'b01);
        write_reg(16'h8200, 16'h0000, 2'b11);
        write_reg(16'h8208, 16'd1, 2'b11);
        write_reg(16'h820A, 16'h0001, 2'b01);
        repeat(4) @(posedge clk);
        #1;
        check(dut.mtime[15:0], 16'd2, "Prescale 1");

        write_reg(16'h820A, 16'h0000, 2'b01);
        write_reg(16'h8200, 16'h0000, 2'b11);
        write_reg(16'h8208, 16'd49, 2'b11);
        write_reg(16'h820A, 16'h0001, 2'b01);
        repeat(49) @(posedge clk);
        #1;
        check(dut.mtime[15:0], 16'd0, "Prescale 49 before tick");

        @(posedge clk);
        #1;
        check(dut.mtime[15:0], 16'd1, "Prescale 49 after tick");

        write_reg(16'h820A, 16'h0000, 2'b01);
        repeat(5) @(posedge clk);
        #1;
        check(dut.mtime[15:0], 16'd1, "Timer disabled");
        
       write_reg(16'h8208, 16'd0, 2'b11); // 
        check({15'd0, tick}, 16'd0, "tick low while EN=0");
        write_reg(16'h820A, 16'h0001, 2'b01);
        check({15'd0, tick}, 16'd1, "tick high with prescale 0");
        write_reg(16'h820A, 16'h0000, 2'b01); // back to EN=0 for T20-4

        $display(" T20-4: Timer interrupt");
        write_reg(16'h8200, 16'hFFFF, 2'b11);
        write_reg(16'h8202, 16'h0000, 2'b11);
        write_reg(16'h8208, 16'd0, 2'b11);
        write_reg(16'h8204, 16'h0000, 2'b11);
        write_reg(16'h8206, 16'h0001, 2'b11);
        write_reg(16'h820A, 16'h0001, 2'b01);

        repeat(3) @(posedge clk);
        #1;
        check(irq_timer, 1'b1, "Timer interrupt generated");

        write_reg(16'h8206, 16'h0002, 2'b11);
        repeat(2) @(posedge clk);
        #1;
        check(irq_timer, 1'b0, "Timer interrupt cleared");
 // equality: frezing the counter, put mtime exactly at / just below mtimecmp
        write_reg(16'h820A, 16'h0000, 2'b01);
        write_reg(16'h8204, 16'h1000, 2'b11);
        write_reg(16'h8206, 16'h0000, 2'b11);// mtimecmp = 0x00001000
        write_reg(16'h8200, 16'h0FFF, 2'b11);
        write_reg(16'h8202, 16'h0000, 2'b11); // mtime = 0x00000FFF
        repeat(2) @(posedge clk);
        #1;
        check(irq_timer, 1'b0, "mtime just below mtimecmp");
        write_reg(16'h8200, 16'h1000, 2'b11); // mtime = mtimecmp
        repeat(2) @(posedge clk);
        #1;
        check(irq_timer, 1'b1, "mtime equal to mtimecmp");

       
        $display("T20-8: bus_checker on timer slave port");
        chk.report;
        errors = errors + bc_err;
        if (errors == 0)
            $display("PASS");
        else
            $display("FAIL: %0d errors", errors);


        #20 $finish;
    end

endmodule
