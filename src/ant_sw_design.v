`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/05/29 10:30:42
// Design Name: 
// Module Name: ant_sw_design
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module ant_sw_design(
	input 	wire				 i_clk			     	,	//  100MHz
	input	wire				 i_rst					,   //
	
   	(*mark_debug="true"*)input   wire                 i_txnrx                ,
   	(*mark_debug="true"*)input   wire                 s_TR_SW_tx             ,
    (*mark_debug="true"*)input   wire                 resp_pass_done         ,	 
    (*mark_debug="true"*)input   wire      [7:0]      i_TR_SEL               ,
    (*mark_debug="true"*)input   wire                 i_TR_SEL_en            ,
    (*mark_debug="true"*)output  reg                  o_ant_sw
	
    );
	
// ila_ant_sw ila_ant_sw
    // (
        // .clk                            (i_clk               ),
        // .probe0                         (i_txnrx             ),
        // .probe1                         (s_TR_SW_tx          ),
        // .probe2                         (resp_pass_done      ),
        // .probe3                         (i_TR_SEL            ),
        // .probe4                         (i_TR_SEL_en         ),
        // .probe5                         (o_ant_sw            )
    // );	
	
(*mark_debug="true"*)reg   s_TR_SW_tx_r;
always@(posedge i_clk)	begin
	if(i_rst)begin
		s_TR_SW_tx_r     <=  1'd0       ;
	end
	else begin
		s_TR_SW_tx_r     <=  s_TR_SW_tx     ;	
	end
end
	
(*mark_debug="true"*)reg  	rx_ok;

always@(posedge i_clk)	begin
	if(i_rst)begin
		rx_ok     <=  1'd0       ;
	end
	else if(resp_pass_done) begin
		rx_ok     <=  1'b1     ;	
	end
	else if(s_TR_SW_tx_r&&(!s_TR_SW_tx)) begin
		rx_ok     <=  1'b0     ;	
	end	
	else  begin
		rx_ok     <=  rx_ok     ;	
	end	
end
	
(*mark_debug="true"*)reg [31:0] cnt;
(*mark_debug="true"*)reg [2:0]  state;
(*mark_debug="true"*)reg        i_txnrx_r;
always@(posedge i_clk)	begin
	if(i_rst)begin
		i_txnrx_r       <=  1'd0       ;
	end
	else begin
		i_txnrx_r       <=  i_txnrx     ;	
	end
end

always@(posedge i_clk)	begin
	if(i_rst)begin
		state           <=  3'd0       ;
		cnt             <=  32'd0      ;
	    o_ant_sw        <=  1'b0       ;	
	end
	else begin
		case(state)
			3'd0:begin
				if(i_TR_SEL_en)begin
					state           <=  state+1    ;
					cnt             <=  32'd0      ;						
				end			
				else begin
					state    		<=  state      ;
					cnt   		    <=  32'd0      ;						
				end 
			end 
			3'd1:begin
				if(i_txnrx)begin
					state           <=  3'd5       ;
					cnt             <=  32'd0      ;						
				end			
				else begin
					state    		<=  state+1    ;
					cnt   		    <=  32'd0      ;						
				end 
			end 
			3'd2:begin
				if(cnt>=32'd1299999)begin
					state           <=  state+1    ;
					cnt             <=  32'd0      ;						
				end			
				else begin
				    if(i_txnrx)begin
						state    		<=  3'd5    ;
						cnt   		    <=  32'd0      ;	
					end
				    else begin
						state    		<=  state      ;
						cnt   		    <=  cnt+1      ;	
					end					
				end 
			end 					
			3'd3:begin
				if(rx_ok)begin
					state           <=  3'd5       ;					
				end			
				else begin
					state    		<=  3'd7      ;						
				end 
			end 
			
			
			3'd5:begin
				if(i_txnrx_r&&(!i_txnrx))begin
					state           <=  state+1    ;					
				end			
				else begin
					state    		<=  state      ;						
				end 
			end 
			3'd6:begin
				if(cnt>=32'd249999)begin
					state           <=  state+1    ;
					cnt             <=  32'd0      ;						
				end			
				else begin
					state    		<=  state      ;
					cnt   		    <=  cnt+1      ;						
				end 
			end 
			3'd7:begin
				state           <=  3'd0           ;
				o_ant_sw        <=  i_TR_SEL[0]    ;	
			end 			
			default:begin
				state    		<=  3'd0   ;
				cnt   		    <=  18'd0  ;				
			end 
		endcase
	end 
end 		
	
endmodule
