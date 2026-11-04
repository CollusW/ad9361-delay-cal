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


module ad_frm_bypass(
	input 	wire				i_clk_125M				,	//
	input 	wire				i_clk_10M				,	//
	input	wire				i_rst					,   //

    input	wire				i_req_valid				,	//
    input	wire	[7:0]		i_req_data				,	//

    input   wire                i_passdata_en           ,
	output  wire   [7:0]        o_passdata              ,
    output 	wire 		        o_pass_rdy       			//透传包读取开始

    );
	
	
	localparam	FRAME_HEART			=	16'hEB_90   	;	//  422请求包帧头
	
	localparam	COMD_YW			    =	8'h21			,	//  业务反馈包透传
				COMD_SElCAL		    =	8'hf0			,   //  自检请求包
				COMD_DANID			=	8'hf1			,	//  DANID 配置请求包
				COMD_FREQCTRL		=	8'hf2			,	//  RF frequency control请求包
				COMD_ANTISEL		=	8'hf3			,	//  anti sel config请求包
				COMD_WORKMODE   	=	8'hf4			,	//  work mode control 请求包
				COMD_AGC			=	8'he0			,	//  AGC control 请求包
				COMD_ADCESRC	    =	8'he1			,	//  ADC source control 请求包
				COMD_REDUCT			=	8'he2			,	//  衰减控制请求包
				COMD_UARTLOOP		=	8'he3			,	//  422串口回环使能请求包
				COMD_RDBACKPAR		=	8'he4			;	//  下发回读参数请求包
	
	localparam	FRAME_H				=	4'd0			,	//  等待帧头
				FRAME_CMD		    =	4'd1			,   //  字节预留
				WR_HCMD 		    =	4'd2			,   //  字节预留
				FRAME_LEN			=	4'd3			,   //  接收帧指令
				FRAME_DATA		    =	4'd4			,   //  接收422接收协议文件总大小
				FRAME_SUM			=	4'd5			,   //  校验和
				FRAME_WAIT0			=	4'd6			,   //  422接收协议数据
				FRAME_TAIL  	    =	4'd7			,   //  422接收协议数据
				RD_FIFO				=	4'd8			;    //  422接收协议数据
					
				
reg   [7:0]         o_frm_dat1            ;
reg   [7:0]         o_frm_dat2            ;
reg   [7:0]         o_frm_dat3            ;
reg   [7:0]         o_frm_dat4            ;
reg   [7:0]         o_frm_dat5            ;
reg   [7:0]         o_frm_dat6            ;
reg   [7:0]         o_frm_dat7            ;
reg   [7:0]         o_frm_dat8            ;
reg   [7:0]         o_frm_dat9            ;
reg   [7:0]         o_cmd_type            ;
reg					o_frame_done		  ;//一帧正确接收完成
reg 		        o_frame_error		  ;//当前帧校验不通过
reg                 o_pass_start          ;
reg                 o_pass_end            ;
	
	
reg	[7:0] 						fifo_din			;	//时钟域转换FIFO写数据
reg 							fifo_wr_en          ;   //时钟域转换FIFO写使能
wire 							fifo_rd_en			;   //时钟域转换FIFO读使能
wire[7:0] 						fifo_dout	        ;   //时钟域转换FIFO读数据
wire 							fifo_full	        ;   //时钟域转换FIFO满标志
wire 							fifo_empty	        ;   //时钟域转换FIFO空标志

reg	[7:0]						fifo_dout0			;	//时钟域转换FIFO读数据打拍
reg	[7:0]						fifo_dout1			;	//时钟域转换FIFO读数据打拍
wire							start_en			;	//检测到帧头标志

reg	[15:0]						frame_cnt			;	//帧计数
reg	[15:0]						fram_size			;	//帧计数
reg	[7:0]						cmd_type			;	//帧类型
reg	[7:0]						data_sum			;	//本地计算累加和	
reg								buffer_rst			;	//422接收协议数据缓存空间复位信号
reg	[7:0] 						buffer_din			;	//422接收协议数据缓存空间输入数据
reg 							buffer_wr_en		;	//422接收协议数据缓存空间写使能
//wire 							buffer_rd_en		;	//422接收协议数据缓存空间读使能
//wire[7:0] 						buffer_dout		    ;	//422接收协议数据缓存空间读数据
wire 							buffer_full		    ;	//422接收协议数据缓存空间满标志
wire 							buffer_empty		;	//422接收协议数据缓存空间空标志
reg[2:0]                        wrht_cnt             ;
reg[3:0]                        wait0_cnt           ;
reg                             pass_flag           ;    //透传包数据有效标志
(*fsm_safe_state = "reset_state"*)reg	[3:0]		state;	//状态机状态
   ireq_update_fifo ireq_update_fifo_inst (
     .rst						(i_rst				),	// input wire rst
     .wr_clk					(i_clk_125M			),	// input wire wr_clk
     .rd_clk					(i_clk_10M			),	// input wire rd_clk
	 
     .din						(fifo_din			),	// input wire [31 : 0] din
     .wr_en						(fifo_wr_en			),	// input wire wr_en
     .rd_en						(fifo_rd_en			),	// input wire rd_en
     .dout						(fifo_dout 			),	// output wire [7 : 0] dout
     .full						(fifo_full 			),	// output wire full
     .empty						(fifo_empty			)	// output wire empty
   );				

//###############将请求包打拍写入FIFO#######################//
	always @(posedge i_clk_125M) begin
		fifo_din	<= i_req_data		;	
        fifo_wr_en	<= i_req_valid 		;	//由于数据源是来自EMIF，故不存在数据反压
	end

//##########################################################//


	assign fifo_rd_en = ~fifo_empty 	;	//FIFO非空就读			
			
			
//###############将读取的数据所存一次#####################//			
	always @(posedge i_clk_10M) begin
		if(i_rst == 1'd1) begin
			fifo_dout0 <= 8'd0			;
			fifo_dout1 <= 8'd0			;
		end
		else if(fifo_rd_en == 1'd1) begin
			fifo_dout0 <= fifo_dout		;
			fifo_dout1 <= fifo_dout0	;
		end
		else begin
			fifo_dout0 <= fifo_dout0	;
			fifo_dout1 <= fifo_dout1	;
		end
	end	

//##########################################################//	
				
	assign start_en = (fifo_rd_en == 1'd1) && ({fifo_dout0,fifo_dout} == FRAME_HEART);	//滑窗判断帧头
							
//###############解析数据请求包状态机#####################//	
	always @(posedge i_clk_10M) begin
		if(i_rst) begin
			state				<= 4'd0	;
			frame_cnt			<= 16'd0;
			fram_size			<= 16'd0;
			cmd_type			<= 8'd0	;
			o_cmd_type          <= 8'd0;
			data_sum			<= 8'd0;
			wrht_cnt            <= 3'd0 ;
			wait0_cnt           <= 4'd0 ;
			pass_flag           <= 1'b0 ;
			
            o_frm_dat1          <= 8'd0 ;
            o_frm_dat2          <= 8'd0 ;
            o_frm_dat3          <= 8'd0 ;
            o_frm_dat4          <= 8'd0 ;
            o_frm_dat5          <= 8'd0 ;
            o_frm_dat6          <= 8'd0 ;
            o_frm_dat7          <= 8'd0 ;
            o_frm_dat8          <= 8'd0 ;
            o_frm_dat9          <= 8'd0 ;
			
			buffer_rst			<= 1'd1	;
			buffer_din			<= 8'd0	;
			buffer_wr_en		<= 1'b0	;
			o_frame_done		<= 1'b0	;
			o_frame_error       <= 1'b0;
			o_pass_start        <= 1'b0	; 
			o_pass_end          <= 1'b0	; 
		end else begin
			case(state)
				FRAME_H	 : begin	                                //4'd0,等待帧头	
						cmd_type			<= cmd_type			;	//当前包包类型所存
						data_sum			<= 8'd0			    ;
						wrht_cnt            <= 3'd0             ;
                        wait0_cnt           <= 4'd0             ;
			            fram_size			<= 16'd0            ;
					    pass_flag           <= 1'b0             ;
						buffer_rst			<= 1'b0				;
						buffer_din			<= 8'd0				;
						buffer_wr_en		<= 1'b0				;
						o_frame_done		<= 1'b0				;				
			            o_pass_start        <= 1'b0	            ; 
			            o_pass_end          <= 1'b0	            ; 
						o_frame_error       <= 1'b0             ;
						if(start_en == 1'd1) begin					//检测到帧头标志
							state		<= FRAME_CMD	     	;	
							frame_cnt	<= 0            		;	//由于检测到帧头时已经接收到两个字节的数据，故加2
						end
						else begin
							state		<= state				;
							frame_cnt	<= 16'd0 				;
						end
					end
					
				FRAME_CMD	 : begin	                            //4'd1,接收cmdd
						if(fifo_rd_en == 1'd1) begin				//读取一个字节的数据
							case(fifo_dout)
                            COMD_YW			:  begin state  <= WR_HCMD  ; cmd_type <= fifo_dout; frame_cnt <= frame_cnt + 1'b1;	data_sum <= data_sum + fifo_dout;  end 			
                            COMD_SElCAL		:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= frame_cnt + 1'b1;	data_sum <= data_sum + fifo_dout;  end 							
                            COMD_DANID		:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= frame_cnt + 1'b1;	data_sum <= data_sum + fifo_dout;  end 						
                            COMD_FREQCTRL	:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= frame_cnt + 1'b1;	data_sum <= data_sum + fifo_dout;  end 					
                            COMD_ANTISEL	:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= frame_cnt + 1'b1;	data_sum <= data_sum + fifo_dout;  end 						
                            COMD_WORKMODE 	:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= frame_cnt + 1'b1;	data_sum <= data_sum + fifo_dout;  end 					
                            COMD_AGC		:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= frame_cnt + 1'b1;	data_sum <= data_sum + fifo_dout;  end 						
                            COMD_ADCESRC	:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= frame_cnt + 1'b1;	data_sum <= data_sum + fifo_dout;  end 						
                            COMD_REDUCT		:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= frame_cnt + 1'b1;	data_sum <= data_sum + fifo_dout;  end 						
                            COMD_UARTLOOP	:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= frame_cnt + 1'b1;	data_sum <= data_sum + fifo_dout;  end 					
                            COMD_RDBACKPAR	:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= frame_cnt + 1'b1;	data_sum <= data_sum + fifo_dout;  end 					
							default         :  begin state  <= FRAME_H  ; cmd_type <= 8'd0     ; frame_cnt <= 16'd0           ;	data_sum <= 8'd0              ;  end 	
							endcase 
						end
						else begin
							state		<= state				;
							frame_cnt	<= frame_cnt			;
							data_sum	<= data_sum				;
							cmd_type    <= cmd_type             ; 
						end
					end
					
				WR_HCMD	 : begin				                    //产生透传包的帧头和帧命令
				       ///////////////////
					     pass_flag           <= 1'b1             ;
				        if(wrht_cnt>=3)begin 
						    state        <= FRAME_LEN             ;
							wrht_cnt      <= 3'd0                  ;
							buffer_wr_en <= 1'b0	              ;
						end else begin 
						    state        <= WR_HCMD               ; 
							wrht_cnt      <= wrht_cnt  + 1'b1       ;
							buffer_wr_en <= 1'b1	              ;
						end 
                        //////////////////
						if(wrht_cnt == 3'd0)
						    buffer_din   <=  8'heb;
						else if(wrht_cnt == 3'd1)
						    buffer_din   <=  8'h90;
						else 
						    buffer_din   <=  COMD_YW;
						///////////////////////////
				        end 
					
				FRAME_LEN	 : begin	//4'd4,接收命令
						if(fifo_rd_en == 1'd1) begin				//读取一个字节的数据
						     fram_size        <=  fifo_dout             ;
						     data_sum	      <=  data_sum + fifo_dout  ;
						     frame_cnt        <=  frame_cnt + 1'b1      ;
							 state            <=  FRAME_DATA            ;
						     if(pass_flag)begin
                                 buffer_din   <=  fifo_dout             ;
                                 buffer_wr_en <=  1'b1	                ;								 
							 end else begin 
                                 buffer_wr_en <=  1'b0	                ;
							 end 
					    end else begin 
							state		      <= state				    ;
							frame_cnt	      <= frame_cnt 			    ;
							data_sum	      <= data_sum 			    ;						
							fram_size	      <= fram_size 			    ;
                            buffer_wr_en      <=  1'b0	                ;							
					    end 
						end 
					
				FRAME_DATA	 : begin	                            //获取有效数据
						if(fifo_rd_en == 1'd1) begin				
						    if(pass_flag)begin
							     if(frame_cnt >= (fram_size -16'd1)) begin
							     	 state			<= FRAME_SUM						;
							     	 frame_cnt		<= frame_cnt + 1'b1					;
							     	 data_sum		<= data_sum        				    ;
									 buffer_wr_en   <= 1'b0	                            ;	
									 buffer_din     <= fifo_dout                        ;	
							     end
							     else begin
							     	 state			<= state							;
							     	 frame_cnt		<= frame_cnt + 1'b1        			;
									 data_sum		<= data_sum + fifo_dout				;
									 buffer_wr_en   <= 1'b1	                            ;	
									 buffer_din     <= fifo_dout                        ;		
							     end
							end else begin 
							     if(frame_cnt >= (fram_size -16'd1)) begin
							     	 state			<= FRAME_SUM						;
							     	 frame_cnt		<= frame_cnt + 1'b1					;
							     	 data_sum		<= data_sum    			            ;
							     end
							     else begin
							     	 state			<= state							;
							     	 frame_cnt		<= frame_cnt + 1'b1					;
							     	 data_sum		<= data_sum + fifo_dout				;
									 case(frame_cnt)
									 16'd2 :  begin o_frm_dat1   <=  fifo_dout; end 
									 16'd3 :  begin o_frm_dat2   <=  fifo_dout; end 
									 16'd4 :  begin o_frm_dat3   <=  fifo_dout; end 
									 16'd5 :  begin o_frm_dat4   <=  fifo_dout; end 
									 16'd6 :  begin o_frm_dat5   <=  fifo_dout; end 
									 16'd7 :  begin o_frm_dat6   <=  fifo_dout; end 
									 16'd8 :  begin o_frm_dat7   <=  fifo_dout; end 
									 16'd9 :  begin o_frm_dat8   <=  fifo_dout; end 
									 16'd10:  begin o_frm_dat9   <=  fifo_dout; end 
									 default: begin  
                                              o_frm_dat1   <=  fifo_dout;
                                              o_frm_dat2   <=  fifo_dout;
                                              o_frm_dat3   <=  fifo_dout;
                                              o_frm_dat4   <=  fifo_dout;
                                              o_frm_dat5   <=  fifo_dout;
                                              o_frm_dat6   <=  fifo_dout;
                                              o_frm_dat7   <=  fifo_dout;
                                              o_frm_dat8   <=  fifo_dout;
                                              o_frm_dat9   <=  fifo_dout;
									 end 
									 endcase 
							     end
							end 
				       end else begin 
							state				<= state		;
							frame_cnt			<= frame_cnt	;
							data_sum			<= data_sum 	;					   
					        buffer_wr_en        <= 1'b0         ;	
                       end 					   
					   //////////////////		
					end 	
				FRAME_SUM	 : begin	                                  //4'd13,校验和
				       /////////////////////////////////
				       if(fifo_dout == data_sum)begin 
					       o_cmd_type    <= cmd_type;
					       o_frame_done  <= 1'b1;
					   end else if(fifo_dout != data_sum)begin 
					       o_frame_error  <= 1'b1;
					   end else begin 
					       o_frame_done   <= 1'b0;
					       o_frame_error  <= 1'b0;
					   end 
					   //////////////////////////////
					   if(pass_flag)begin 
					        if(o_frame_error)begin
				                buffer_rst     <= 1'b1             ;
                                state		   <= FRAME_WAIT0	   ;	//等待复位生效		
                                pass_flag      <= 1'b0             ; 								
					        end else if(o_frame_done)begin
                                state		   <= FRAME_TAIL	   ;	//跳转到写帧尾		
								pass_flag      <= 1'b0             ; 
                            end	else begin 
							    state          <= state            ;
                            end 							
					   end else begin
					       state   <= FRAME_H   ;    //跳转帧头
					   
					   end
				       /////////////////////////////
                       end	
                FRAME_WAIT0: begin 
				       o_frame_error  <= 1'b0;
				       if(wait0_cnt >=  4'd7)begin 
					        wait0_cnt      <= 4'd0 ;
				            buffer_rst     <= 1'b0 ;                           //reset finish
							state          <= FRAME_H   ;                      //跳转帧头
				       end else begin
					        wait0_cnt      <= wait0_cnt + 1'b1;
					        state          <= state;
					   end 
					   end 
			    FRAME_TAIL: begin                                              //透传包写帧尾
				        o_frame_done   <= 1'b0;
						
				        if(wrht_cnt>=3)begin 
						    state         <= RD_FIFO               ;
							wrht_cnt      <= 3'd0                  ;
							buffer_wr_en  <= 1'b0	               ;
							o_pass_start  <= 1'b1                  ; 
						end else begin 
						    state        <= state                  ; 
							wrht_cnt     <= wrht_cnt  + 1'b1       ;
							buffer_wr_en <= 1'b1	               ;
							o_pass_start <= 1'b0                   ; 
						end 						
						
						if(wrht_cnt == 3'd0)
						    buffer_din   <=  data_sum;
						else 
						    buffer_din   <=  8'hAA ;
						
						
				        end 
				RD_FIFO	: begin	                                          //读取校验后的透传数
				        o_pass_start  <= 1'b0                       ; 
						if(buffer_empty == 1'b1) begin			          //缓存空间数据读取完毕
							state		 	<= FRAME_H		        ;
							o_pass_end  	<= 1'd1			        ;	  //422接收协议数据包被读取完毕
						end else begin                              
							state		 	<= state		        ;
							o_pass_end 	    <= 1'b0     	        ;
						end
					    end
			default: begin
					state				<= FRAME_H	;
					frame_cnt			<= 16'd0;
					cmd_type			<= 8'd0	;
					data_sum			<= 8'd0;
					buffer_rst			<= 1'b0	;
					buffer_din			<= 8'd0	;
					buffer_wr_en		<= 1'b0	;
					o_frame_done		<= 1'b0 ;
				end
			   endcase
   end 
   end 

//#####################422接收协议数据缓存####################//	
   update_buffer update_buffer_inst (
    .clk						(i_clk_10M			),	// input wire clk
    .srst						(buffer_rst			),	// input wire srst
    .din						(buffer_din			),	// input wire [7 : 0] din
    .wr_en						(buffer_wr_en		),  // input wire wr_en
    .rd_en						(i_passdata_en		),  // input wire rd_en
    .dout						(o_passdata  		),	// output wire [7 : 0] dout
    .full						(buffer_full		),	// output wire full
    .empty						(buffer_empty		)  	// output wire empty
   );
	
	assign o_pass_rdy    = (state== RD_FIFO)? ~buffer_empty : 1'b0 	;	//422接收协议驱动读取422接收协议数据

//##########################################################//
endmodule
