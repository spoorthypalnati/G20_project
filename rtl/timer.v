`default_nettype none
`include "rv16_defs.vh"

module timer (
	input wire clk, rst,
	input wire req, we,
	input wire [15:0] addr, wdata,
	input wire [1:0] be,
	output reg [15:0] rdata,
	output wire ready,
	output reg irq_timer,
	output wire tick
);

	localparam [2:0] MTIME_LO = 3'd0, MTIME_HI = 3'd1, MTIMECMP_LO = 3'd2, MTIMECMP_HI = 3'd3, PRESCALE = 3'd4, CTRL = 3'd5;
	
	reg [31:0] mtime, mtimecmp;
	reg [15:0] prescale, pcnt, shadow;
	reg en;
	
	wire [2:0] sel = addr[3:1];
	wire wr = req & we;
	wire rd = req & ~we;
	wire match = (mtime >= mtimecmp);
	
	wire unused = &{1'b0, addr[15:4], addr[0]};
	
	assign ready = req;
	assign tick = en & (pcnt == prescale);
	
	always @* begin
		rdata = 16'd0;
		
		if (req) begin
			case (sel)
				MTIME_LO: rdata = mtime[15:0];
				MTIME_HI: rdata = shadow;
				MTIMECMP_LO: rdata = mtimecmp[15:0];
				MTIMECMP_HI: rdata = mtimecmp[31:16];
				PRESCALE: rdata = prescale;
				CTRL: rdata = {15'd0, en};
				default: rdata = 16'd0;
			endcase
		end
	end
	
	always @(posedge clk) begin
		if (rst) begin
			mtime <= 32'd0;
			mtimecmp <= 32'hFFFFFFFF;
			prescale <= 16'd49;
			pcnt <= 16'd0;
			shadow <= 16'd0;
			en <= 1'b1;
			irq_timer <= 1'b0;
		end else begin
			irq_timer <= match;
			
			if (en) begin
				if (tick) begin
					pcnt <= 16'd0;
					mtime <= mtime + 32'd1;
				end else
					pcnt <= pcnt + 16'd1;
			end
			
			if (rd && sel == MTIME_LO)
				shadow <= mtime[31:16];
				
			if (wr) begin
				case (sel)
				
					MTIME_LO: begin
						if (be[0]) mtime[7:0] <= wdata[7:0];
						if (be[1]) mtime[15:8] <= wdata[15:8];
					end
					
					MTIME_HI: begin
						if (be[0]) mtime[23:16] <= wdata[7:0];
						if (be[1]) mtime[31:24] <= wdata[15:8];
					end
					
					MTIMECMP_LO: begin
						if (be[0]) mtimecmp[7:0] <= wdata[7:0];
						if (be[1]) mtimecmp[15:8] <= wdata[15:8];
					end
					
					MTIMECMP_HI: begin
						if(be[0]) mtimecmp[23:16] <= wdata[7:0];
						if(be[1]) mtimecmp[31:24] <= wdata[15:8];
					end
					
					PRESCALE: begin
						if (be[0]) prescale[7:0] <= wdata[7:0];
						if (be[1]) prescale[15:8] <= wdata[15:8];
						pcnt <= 16'd0;
					end
					CTRL: begin
						if (be[0]) en <= wdata[0];
					end
					
					default: ;
				endcase
			end
		end
	end
endmodule 
`default_nettype wire
