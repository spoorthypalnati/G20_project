
`default_nettype none
`include "rv16_defs.vh"


module intc(
input wire clk,
input wire rst,
input wire req,
input wire we,
input wire [15:0] addr,
input wire [15:0] wdata,
input wire [1:0] be,
output reg [15:0] rdata,
output wire ready,
input wire [7:0] irq_src,
output reg irq_ext
);
 reg [7:0] enable, trigger, edge_pend, src_d;  
 wire [7:0] pending = (trigger & edge_pend) | (~trigger & irq_src);
 assign ready = req;
 
 //addtional signal
 wire [7:0] edge_rise;
 wire [7:0] pend_en;
 wire [7:0] clear_mask;
 
 wire hit;
 wire sel_pending, sel_enable, sel_trigger, sel_claim;
 wire wr_lo;
 
 assign edge_rise = irq_src & ~src_d;  
 //   edge rise = 1 only when irq_src = 1(current), src_d = 0(prev) i.e. 0 -> 1 change
 assign pend_en = pending & enable;
 //checking 2 conditions interrpt pending? interrupt enabled - both must be true

 assign hit = (addr[15:3] == 13'h1060); //checking if the upper 13 bits of this addr equal to INTC adress region
 assign sel_pending = hit & (addr[2:1] == 2'd0);
 assign sel_enable  = hit & (addr[2:1] == 2'd1); 
 assign sel_trigger  = hit & (addr[2:1] == 2'd2);     
 assign sel_claim = hit & (addr[2:1] == 2'd3);     
 
 assign wr_lo = req & we & be[0];
 
 assign clear_mask = (wr_lo & sel_pending) ? wdata[7:0] : 8'h00;
 
 always @(posedge clk) begin
    src_d <= irq_src; // tracks i/p even during resets
    
    if (rst) begin
        enable <= 8'h00;
        trigger <= 8'h00;
        edge_pend <= 8'h00;
        irq_ext <= 1'b0;
    end
    else begin
        edge_pend <= ((edge_pend & ~clear_mask) | edge_rise) & trigger;
    
        if(wr_lo & sel_enable) enable <= wdata[7:0];
        if(wr_lo & sel_trigger) trigger <= wdata[7:0];
    
        irq_ext <= |pend_en;
        end
    end
    
 //encoding

 reg [3:0] claim_value;
 always @(*) begin
    if(pend_en[0]) claim_value = 4'd1;
    else if(pend_en[1]) claim_value = 4'd2;
    else if (pend_en[2]) claim_value = 4'd3;
    else if(pend_en[3]) claim_value = 4'd4;
    else if (pend_en[4]) claim_value = 4'd5;
    else if(pend_en[5]) claim_value = 4'd6;
    else if(pend_en[6]) claim_value = 4'd7;
    else if(pend_en[7]) claim_value = 4'd8;
    else claim_value = 4'd0;
  end
  
  //register read logic
  // upper byte is 0 always
  
  always @(*) begin
    rdata = 16'h0000;
    if(req & ~we) begin
        if     (sel_pending) rdata[7:0] = pending;
        else if(sel_enable) rdata[7:0] = enable;
        else if(sel_trigger) rdata[7:0] = trigger;
        else if(sel_claim) rdata[3:0] = claim_value;
        end
    end
 
    
endmodule
`default_nettype wire
