`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2020/10/26 15:26:24
// Design Name: 
// Module Name: frame_req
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


module frame_resp_par_heart(
	input 	wire				 i_clk_125M				,	//
	input 	wire				 i_clk_10M				,	//
(*mark_debug="true"*)	input	wire				 i_rst					,   //
								 
    input   wire                 i_data_en               ,
	output  wire   [7:0]         o_data                  ,
    output  wire                 o_data_rdy              ,
	output  reg                  o_frm_start             , // for test 
	output  reg                  o_frm_end               , // for test 
	
	input   wire   [7:0]         i_frm_len               ,  //除帧头和帧尾的长度
    input   wire   [7:0]         i_frm_dat1              ,
    input   wire   [7:0]         i_frm_dat2              ,
    input   wire   [7:0]         i_frm_dat3              ,
    input   wire   [7:0]         i_frm_dat4              ,
    input   wire   [7:0]         i_frm_dat5              ,
    input   wire   [7:0]         i_frm_dat6              ,
    input   wire   [7:0]         i_frm_dat7              ,
    input   wire   [7:0]         i_frm_dat8              ,
    input   wire   [7:0]         i_frm_dat9              ,
    input   wire   [7:0]         i_frm_rsv               ,
	input   wire   [7:0]         i_cmd_type              ,

(*mark_debug="true"*)    input	wire				 i_frame_en   		     	//一帧正确接收完成

    );
	
	
//	localparam	FRAME_HEART			=	16'hEB_90   	;	//  422请求包帧头
//	
//	localparam	COMD_YW			    =	8'h21			,	//  业务反馈包透传
//				COMD_SElCAL		    =	8'hf0			,   //  自检请求包
//				COMD_DANID			=	8'hf1			,	//  DANID 配置请求包
//				COMD_FREQCTRL		=	8'hf2			,	//  RF frequency control请求包
//				COMD_ANTISEL		=	8'hf3			,	//  anti sel config请求包
//				COMD_WORKMODE   	=	8'hf4			,	//  work mode control 请求包
//				COMD_AGC			=	8'he0			,	//  AGC control 请求包
//				COMD_ADCESRC	    =	8'he1			,	//  ADC source control 请求包
//				COMD_REDUCT			=	8'he2			,	//  衰减控制请求包
//				COMD_UARTLOOP		=	8'he3			,	//  422串口回环使能请求包
//				COMD_RDBACKPAR		=	8'he4			;	//  下发回读参数请求包
	
	localparam	FRAME_H1		    =	5'd0			,	//  帧头eb
				FRAME_H2		    =	5'd1			,   //  帧头90
				FRAME_CMD		    =	5'd2			,   //  帧头90
				FRAME_LEN 		    =	5'd3			,   //  帧长
				FRAME_DATA1			=	5'd4			,   //  数据1
				FRAME_DATA2		    =	5'd5			,   //  数据2
				FRAME_DATA3			=	5'd6			,   //  数据3
				FRAME_DATA4			=	5'd7			,   //  数据3
				FRAME_DATA5  	    =	5'd8			,   //  数据4
				FRAME_DATA6  	    =	5'd9			,   //  数据5
				FRAME_DATA7  	    =	5'd10			,   //  数据6
				FRAME_DATA8  	    =	5'd11			,   //  数据7
				FRAME_DATA9  	    =	5'd12			,   //  数据8
				FRAME_RSV   	    =	5'd13			,   //  校验和
				FRAME_SUM   	    =	5'd14			,   //  校验和
				FRAME_T1 	        =	5'd15			,   //  帧尾1
				FRAME_T2  	        =	5'd16			,   //  帧尾2
				FRAME_T3  	        =	5'd17			,   //  帧尾2
				RD_FIFO				=	5'd18			;   //  将组好的帧读出
					
(*mark_debug="true"*)reg [4:0]                          state               ;
(*mark_debug="true"*)reg	[15:0]						frame_cnt			;	
(*mark_debug="true"*)reg	[15:0]						fram_size			;	
(*mark_debug="true"*)reg								buffer_rst		= 1'b0	;	
(*mark_debug="true"*)reg	[7:0] 						buffer_din			;	
(*mark_debug="true"*)reg 							    buffer_wr_en		;	
(*mark_debug="true"*)wire 							    buffer_full		    ;	    
(*mark_debug="true"*)wire 							    buffer_empty		;	    
(*mark_debug="true"*)reg                                s_frame_en_r        ;

reg                              crc_rst;
wire [15:0]                      crc_out;
wire                             crc_out_valid;
reg                              crc_en;
reg[7:0]                         crc_din;
//////////////////////////////////////////////////////
	always @(posedge i_clk_10M) begin
		if(i_rst) begin
		    s_frame_en_r   <= 1'b0;
			fram_size      <= 8'd0;
		end else begin 
		    s_frame_en_r   <= i_frame_en;
			fram_size      <= i_frm_len;
		end 
   end 
//##############回复组帧状态机#####################//	
	always @(posedge i_clk_10M) begin
		if(i_rst) begin
			state				<= 4'd0	;
			frame_cnt			<= 16'd0;
			buffer_din			<= 8'd0	;
			buffer_wr_en		<= 1'b0	;
            crc_din             <= 8'd0 ;	
            crc_en   	        <= 1'b0 ;			
            o_frm_start	        <= 1'b0 ;			
            o_frm_end	        <= 1'b0 ;			
		end else begin
			case(state)
				FRAME_H1 : begin	                                //帧头	1
						buffer_din			<= 8'd0				;
						buffer_wr_en		<= 1'b0				;
						frame_cnt	        <= 0            	;
                        o_frm_start	        <= 1'b0             ;	
						o_frm_end           <= 1'b0             ; 
                        crc_din             <= 8'd0             ;	
                        crc_en   	        <= 1'b0             ;
						if(~s_frame_en_r && i_frame_en) begin					//检测到始标志
							state		        <= FRAME_H2	       ;	
			                buffer_din			<= 8'he4            	;
			                buffer_wr_en		<= 1'b1             	;
						end
						else begin
							state	        	<= state				;
						    buffer_wr_en		<= 1'b0             	;
						end
					end
					
				FRAME_H2: begin	                          
							state		        <= FRAME_CMD     	    ;	
			                buffer_din			<= 8'he4             	;
			                buffer_wr_en		<= 1'b1             	;				
				         end 
					
				FRAME_CMD: begin	                          
							state		        <= FRAME_LEN     	    ;	
			                buffer_din			<= i_cmd_type         	;
			                buffer_wr_en		<= 1'b1             	;
                            crc_din             <= i_cmd_type           ;	
                            crc_en   	        <= 1'b1                 ;						
                            frame_cnt           <= 16'd0                ;						
				         end 
				FRAME_LEN: begin	                          
							state		        <= FRAME_DATA1     	    ;	
			                buffer_din			<= fram_size          	;
			                buffer_wr_en		<= 1'b1             	;
                            crc_din             <= fram_size            ;	
                            crc_en   	        <= 1'b1                 ;								
                            frame_cnt           <= 16'd0                ;										
				         end 						 
				FRAME_DATA1: begin	                          
							state		        <= FRAME_DATA2    	    ;	
			                buffer_din			<= i_frm_dat1          	;
			                buffer_wr_en		<= 1'b1             	;		
                            crc_din             <= i_frm_dat1           ;	
                            crc_en   	        <= 1'b1                 ;							
                            frame_cnt           <= frame_cnt + 1'b1    ;									
				          end 		
				FRAME_DATA2: begin	                          
							state		        <= FRAME_DATA3    	    ;	
			                buffer_din			<= i_frm_dat2          	;
			                buffer_wr_en		<= 1'b1             	;	
                            crc_din             <= i_frm_dat2           ;	
                            crc_en   	        <= 1'b1                 ;								
                            frame_cnt           <= frame_cnt + 1'b1    ;										
				          end 	
				FRAME_DATA3: begin	                          
							state		        <= FRAME_DATA4    	    ;	
			                buffer_din			<= i_frm_dat3          	;
			                buffer_wr_en		<= 1'b1             	;	
                            crc_din             <= i_frm_dat3           ;	
                            crc_en   	        <= 1'b1                 ;									
                            frame_cnt           <= frame_cnt + 1'b1    ;										
				          end 	

				FRAME_DATA4: begin	                          
							state		        <= FRAME_DATA5    	    ;	
			                buffer_din			<= i_frm_dat4          	;
			                buffer_wr_en		<= 1'b1             	;	
                            crc_din             <= i_frm_dat4           ;	
                            crc_en   	        <= 1'b1                 ;										
                            frame_cnt           <= frame_cnt + 1'b1    ;										
				          end 	

				FRAME_DATA5: begin	                          
							state		        <= FRAME_DATA6    	    ;	
			                buffer_din			<= i_frm_dat5          	;
			                buffer_wr_en		<= 1'b1             	;	
                            crc_din             <= i_frm_dat5           ;	
                            crc_en   	        <= 1'b1                 ;								
                            frame_cnt           <= frame_cnt + 1'b1    ;										
				          end 	

				FRAME_DATA6: begin	                          
							state		        <= FRAME_DATA7    	    ;	
			                buffer_din			<= i_frm_dat6          	;
			                buffer_wr_en		<= 1'b1             	;	
                            crc_din             <= i_frm_dat6           ;	
                            crc_en   	        <= 1'b1                 ;									
                            frame_cnt           <= frame_cnt + 1'b1    ;										
				          end 	
				FRAME_DATA7: begin	                          
							state		        <= FRAME_DATA8    	    ;	
			                buffer_din			<= i_frm_dat7          	;
			                buffer_wr_en		<= 1'b1             	;	
                            crc_din             <= i_frm_dat7           ;	
                            crc_en   	        <= 1'b1                 ;							
                            frame_cnt           <= frame_cnt + 1'b1    ;										
				          end 	
				FRAME_DATA8: 	  
                            if(frame_cnt >= fram_size-2)begin 
							     state		        <= FRAME_RSV    	    ;	   
			                     buffer_din			<= i_frm_dat8          	;
			                     buffer_wr_en		<= 1'b1             	;	
                                 crc_din            <= i_frm_dat8           ;	
                                 crc_en   	        <= 1'b1                 ;							
                                 frame_cnt          <= frame_cnt + 1'b1    ;									
                           end else begin 
							     state		        <= FRAME_DATA9    	    ;	
			                     buffer_din			<= i_frm_dat8          	;
			                     buffer_wr_en		<= 1'b1             	;	
                                 crc_din            <= i_frm_dat8           ;	
                                 crc_en   	        <= 1'b1                 ;								
                                 frame_cnt          <= frame_cnt + 1'b1    ;							   
				          end 	
				FRAME_DATA9: 	  
                            if(frame_cnt >= fram_size-1)begin 
							     state		        <= FRAME_SUM    	    ;	   
			                     buffer_din			<= i_frm_dat9          	;
			                     buffer_wr_en		<= 1'b1             	;	
                                 crc_din            <= i_frm_dat9           ;	
                                 crc_en   	        <= 1'b1                 ;							
                                 frame_cnt          <= frame_cnt + 1'b1    ;									
                           end else begin 
							     state		        <= FRAME_RSV    	    ;	
			                     buffer_din			<= i_frm_dat9          	;
			                     buffer_wr_en		<= 1'b1             	;	
                                 crc_din            <= i_frm_dat9           ;	
                                 crc_en   	        <= 1'b1                 ;								
                                 frame_cnt          <= frame_cnt + 1'b1    ;							   
				          end 	
				FRAME_RSV: 	  
                            if(frame_cnt >= fram_size-1)begin 
							     state		        <= FRAME_SUM    	    ;	   
			                     buffer_din			<= i_frm_rsv      	    ;
			                     buffer_wr_en		<= 1'b0             	;	
                                 crc_din            <= i_frm_rsv            ;	
                                 crc_en   	        <= 1'b0                 ;									
                                 frame_cnt          <= frame_cnt            ;
                              //   o_frm_start		<= 1'b1                 ;						 
                           end else begin 
							     state		        <= state    	        ;	
				                 buffer_din			<= i_frm_rsv      	    ;
			                     buffer_wr_en		<= 1'b1             	;	
                                 crc_din            <= i_frm_rsv            ;	
                                 crc_en   	        <= 1'b1                 ;									
                                 frame_cnt          <= frame_cnt + 1'b1     ;					   
				          end 	
						  
				FRAME_SUM: begin	  
							     state		        <= FRAME_T1    	        ;	   
			                     buffer_din			<= crc_out[7:0]         ;
			                     buffer_wr_en		<= 1'b1             	;	
			                  //   o_frm_start	    <= 1'b0                 ;							 
				           end 						  
				FRAME_T1 : begin	  
							    state		        <= FRAME_T2    	        ;	   
			                     buffer_din			<= 8'haa            	;
			                     buffer_wr_en		<= 1'b1             	;																						   
				           end 							  
				FRAME_T2 : begin	  
							    state		        <= RD_FIFO    	        ;	   
			                    buffer_din			<= 8'haa            	;
			                    buffer_wr_en		<= 1'b1             	;									 
				          end 		
//				FRAME_T3 : begin	  
//							    state		        <= RD_FIFO    	        ;	   
//			                    buffer_din			<= 8'haa            	;
//			                    buffer_wr_en		<= 1'b1             	;									 
//				          end 						  
				RD_FIFO	 : 
                        begin 	
                        buffer_wr_en		<= 1'b0            	;						
                        o_frm_start   		<= 1'b0            	;						
						if(buffer_empty == 1'b1) begin   
							state		 	<= FRAME_H1		        ;
							o_frm_end       <= 1'b1;
						end else begin                              
							state		 	<= state		        ;
							o_frm_end       <= 1'b0; 
						end
                        end 
			default: begin
			          state				<= FRAME_H1	;
			          frame_cnt			<= 16'd0;
			          buffer_din		<= 8'd0	;
			          buffer_wr_en		<= 1'b0	;	
                      o_frm_start	    <= 1'b0 ;	
				end
			   endcase
   end 
   end 



////////////////////////////CRC CAL//////////////////////////

crc crc_inst(
  .data_in             (      crc_din           ),
  .crc_en              (      crc_en            ),
  .crc_out             (      crc_out           ),
  .crc_out_valid       (      crc_out_valid     ),
  .rst                 (      i_rst|crc_rst     ),
  .clk                 (      i_clk_10M         )
 );
//////////////crc_rst
	always @(posedge i_clk_10M) 
		if(i_rst) 
            crc_rst  <= 1'b1;
		else if(state==RD_FIFO)
		    crc_rst  <= 1'b1;
		else 
		    crc_rst  <= 1'b0; 
//#####################422接收协议数据缓存####################//	
   update_buffer update_buffer_inst (
    .clk						(i_clk_10M			),	// input wire clk
    .srst						(buffer_rst			),	// input wire srst
    .din						(buffer_din			),	// input wire [7 : 0] din
    .wr_en						(buffer_wr_en		),  // input wire wr_en
    .rd_en						(i_data_en  		),  // input wire rd_en
    .dout						(o_data		        ),	// output wire [7 : 0] dout
    .full						(buffer_full		),	// output wire full
    .empty						(buffer_empty		)  	// output wire empty
   );

	assign o_data_rdy  = (state== RD_FIFO)? ~buffer_empty : 1'b0;
//##########################################################//

endmodule
