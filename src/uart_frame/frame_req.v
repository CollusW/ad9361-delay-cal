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


module frame_req(
	input 	wire				i_clk_125M				,	//
	input 	wire				i_clk_10M				,	//
	input	wire				i_rst					,   //
 ///   input   wire[7:0]           i_DANID                 ,   //拦截DANID 1-8
(*mark_debug="true"*)    input	 wire				 i_req_valid			 ,	//
(*mark_debug="true"*)    input	 wire	[7:0]		 i_req_data				 ,	//
																			 
// (*mark_debug="true"*)    input   wire                i_slot_tx_rdy           ,
// (*mark_debug="true"*)    output   wire               o_passdata_rdy           ,
(*mark_debug="true"*)    output  wire                o_ywdata_valid          ,
(*mark_debug="true"*)	 output  wire   [7:0]        o_ywdata                ,
(*mark_debug="true"*)    output  reg 		         o_pass_start     		 ,	//透传包读取开始
(*mark_debug="true"*)    output  reg 		         o_pass_end       		 ,	//透传包读取结束

	
(*mark_debug="true"*)    output  reg   [7:0]         o_frm_dat1              ,
(*mark_debug="true"*)    output  reg   [7:0]         o_frm_dat2              ,
(*mark_debug="true"*)    output  reg   [7:0]         o_frm_dat3              ,
(*mark_debug="true"*)    output  reg   [7:0]         o_frm_dat4              ,
(*mark_debug="true"*)    output  reg   [7:0]         o_frm_dat5              ,
(*mark_debug="true"*)    output  reg   [7:0]         o_frm_dat6              ,
(*mark_debug="true"*)    output  reg   [7:0]         o_frm_dat7              ,
(*mark_debug="true"*)    output  reg   [7:0]         o_frm_dat8              ,
(*mark_debug="true"*)    output  reg   [7:0]         o_frm_dat9              ,
(*mark_debug="true"*)	 output  reg   [7:0]         o_cmd_type              ,
(*mark_debug="true"*)    output  reg			     o_frame_done  		     ,	//一帧正确接收完成
(*mark_debug="true"*)    output  reg 		         o_frame_error				//当前帧校验不通过

    );
	
	
	localparam	FRAME_HEART			=	8'hE4  	;	//  422请求包帧头
	
	//localparam	COMD_YW			    =	8'h41			,	//  业务反馈包透传  zj主设备下行业务
	localparam	COMD_YW			    =	8'h42			,	//  业务反馈包透传     
				COMD_SElCAL		    =	8'hf0			,   //  自检请求包
				COMD_DANID			=	8'hf2			,	//  DANID 配置请求包
				COMD_FREQCTRL		=	8'hf4			,	//  RF frequency control请求包
				COMD_ANTISEL		=	8'hf6			,	//  anti sel config请求包
				COMD_WORKMODE   	=	8'hf8			,	//  work mode control 请求包
				COMD_AGC			=	8'he0			,	//  AGC control 请求包
				COMD_ADCESRC	    =	8'he2			,	//  ADC source control 请求包
				COMD_REDUCT			=	8'he4			,	//  衰减控制请求包
				COMD_UARTLOOP		=	8'he6			,	//  422串口回环使能请求包
				COMD_TEST   		=	8'hFA			,	//  422串口回环使能请求包
				COMD_RDBACKPAR		=	8'he8			;	//  下发回读参数请求包
	
	localparam	FRAME_H1			=	4'd0			,	//  等待帧头
	        	FRAME_H2			=	4'd12			,	//  等待帧头
				FRAME_CMD		    =	4'd1			,   //  字节预留
				WR_HCMD 		    =	4'd2			,   //  字节预留
				FRAME_LEN			=	4'd3			,   //  接收帧指令
				FRAME_DATA		    =	4'd4			,   //  接收422接收协议文件总大小
				FRAME_CRC			=	4'd5			,   //  校验和
				FRAME_WAIT0			=	4'd6			,   //  422接收协议数据
				FRAME_TAIL  	    =	4'd7			,   //  422接收协议数据
				RD_FIFO				=	4'd8			,   //  422接收协议数据
				YW_TimeZHD   		=	4'd9			,   //  业务数据时间戳信息和制导信息6个字节
				YW_DANID     		=	4'd10			,   //  业务数据DANID
				STCRC_RST     		=	4'd11			;   //  业务数据DANID
					
				
	

(*mark_debug="true"*)reg	[7:0] 					fifo_din			;	//时钟域转换FIFO写数据
(*mark_debug="true"*)reg 							fifo_wr_en          ;   //时钟域转换FIFO写使能
(*mark_debug="true"*)reg 							fifo_rd_en			;   //时钟域转换FIFO读使能
(*mark_debug="true"*)wire   [7:0] 					fifo_dout	        ;   //时钟域转换FIFO读数据
wire 							fifo_full	        ;   //时钟域转换FIFO满标志
wire 							fifo_empty	        ;   //时钟域转换FIFO空标志
reg	[7:0]						fifo_dout0			;	//时钟域转换FIFO读数据打拍
reg	[7:0]						fifo_dout1			;	//时钟域转换FIFO读数据打拍
(*mark_debug="true"*)reg	[15:0]						frame_cnt			;	//帧计数
(*mark_debug="true"*)reg	[15:0]						fram_size			;	//帧计数
(*mark_debug="true"*)reg	[7:0]						cmd_type			;	//帧类型
reg								buffer_rst			;	//422接收协议数据缓存空间复位信号
(*mark_debug="true"*)reg	[7:0] 						buffer_din			;	//422接收协议数据缓存空间输入数据
(*mark_debug="true"*)reg 							    buffer_wr_en		;	//422接收协议数据缓存空间写使能
(*mark_debug="true"*)wire 							    buffer_rd_en		;	//422接收协议数据缓存空间读使能
(*mark_debug="true"*)wire   [7:0] 						buffer_dout		    ;	//422接收协议数据缓存空间读数据
wire 							buffer_full		    ;	//422接收协议数据缓存空间满标志
(*mark_debug="true"*)wire 							buffer_empty		;	//422接收协议数据缓存空间空标志
reg[2:0]                        wrht_cnt            ;
reg[3:0]                        wait0_cnt           ;
reg                             pass_flag           ;    //透传包数据有效标志
(*mark_debug="true"*)reg	[7:0]						crc_lock			;	//帧类型
reg [31:0]                      yw_timestick        ;  //业务数据时间戳
reg [15:0]                      yw_zhd              ;  //zhidao信息有效性
reg[7:0]                        frm_danid           ;
(*mark_debug="true"*)(*fsm_safe_state = "reset_state"*)reg	[3:0]		state;	//状态机状态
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


//	assign fifo_rd_en = ~fifo_empty 	;	//FIFO非空就读			
			
			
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
reg                              crc_rst;
(*mark_debug="true"*)wire [15:0]                      crc_out;
wire                             crc_out_valid;
reg                              crc_en;
reg[7:0]                         crc_din;				
	//assign start_en = (fifo_rd_en == 1'd1) && ({fifo_dout0,fifo_dout} == FRAME_HEART);	//滑窗判断帧头
							
//###############解析数据请求包状态机#####################//	
	always @(posedge i_clk_10M) begin
		if(i_rst) begin
			state				<= 4'd0	;
			frame_cnt			<= 16'd0;
			fram_size			<= 16'd0;
			cmd_type			<= 8'd0	;
			o_cmd_type          <= 8'd0;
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
			
			buffer_rst			<= 1'd1	 ;
			buffer_din			<= 8'd0	 ;
			buffer_wr_en		<= 1'b0	 ;
			o_frame_done		<= 1'b0	 ;
			o_frame_error       <= 1'b0  ;
			o_pass_start        <= 1'b0	 ; 
			o_pass_end          <= 1'b0	 ; 
			crc_lock            <= 8'd0  ;			
			fifo_rd_en          <= 1'b0  ;
			yw_timestick        <= 0     ;
			yw_zhd              <= 16'd0 ;
			frm_danid           <= 8'd0  ;
			
            crc_en              <= 1'b0  ; 
            crc_din             <= 8'd0  ;
		end else begin
			case(state)
				FRAME_H1	 : begin	                                //4'd0,等待帧头	
						cmd_type			<= cmd_type			;	//当前包包类型所存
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
			            crc_lock            <= 8'd0             ;	
                        crc_en              <= 1'b0             ; 
                        crc_din             <= 8'd0             ;
					//	if(fifo_rd_en &&({fifo_dout0,fifo_dout} == FRAME_HEART)) begin					//检测到帧头标志
						if(fifo_rd_en &&(fifo_dout == FRAME_HEART)) begin					//检测到帧头标志
					        fifo_rd_en          <= 1'b0         ;
							state		        <= FRAME_H2	;	
							frame_cnt	        <= 0            ;	//由于检测到帧头时已经接收到两个字节的数据，故加2
						end else if(~fifo_empty)begin 
						    fifo_rd_en          <= 1'b1         ;
							state		        <= state		;
							frame_cnt	        <= 16'd0 		;
						end else begin
						    fifo_rd_en          <= 1'b0         ;
							state				<= state		;
							frame_cnt			<= 16'd0 		;
						end
					end
				FRAME_H2	 : begin	                                //4'd0,等待帧头	
						cmd_type			<= cmd_type			;	//当前包包类型所存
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
			            crc_lock            <= 8'd0             ;	
                        crc_en              <= 1'b0             ; 
                        crc_din             <= 8'd0             ;
					//	if(fifo_rd_en &&({fifo_dout0,fifo_dout} == FRAME_HEART)) begin					//检测到帧头标志
					//	if(fifo_rd_en &&(fifo_dout == FRAME_HEART)) begin					//检测到帧头标志
						if(fifo_rd_en) begin					//检测到帧头标志
						     if(fifo_dout == FRAME_HEART)begin 
					             fifo_rd_en          <= 1'b0         ;
							     state		         <= FRAME_CMD	 ;	
							     frame_cnt	         <= 0            ;	//由于检测到帧头时已经接收到两个字节的数据，故加2
						     end else begin 
					             fifo_rd_en          <= 1'b0         ;
							     state		         <= FRAME_H1 	 ;	
							     frame_cnt	         <= 0            ;	//由于检测到帧头时已经接收到两个字节的数据，故加2
							 end 
						end else if(~fifo_empty)begin 
						    fifo_rd_en          <= 1'b1         ;
							state		        <= state		;
							frame_cnt	        <= 16'd0 		;
						end else begin
						    fifo_rd_en          <= 1'b0         ;
							state		        <= state		;
							frame_cnt	        <= 16'd0 		;
						end
					end
					
				FRAME_CMD	 : begin	                            //4'd1,接收cmdd

						if(fifo_rd_en) begin				//读取一个字节的数据
						    fifo_rd_en          <= 1'b0         ;
                            ///////////////////////
                            
                            crc_din             <= fifo_dout    ;
							case(fifo_dout)
                            COMD_YW			:  begin state  <= WR_HCMD  ; cmd_type <= fifo_dout; frame_cnt <= 16'd0; crc_en  <= 1'b1;  end 			
                            COMD_SElCAL		:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= 16'd0; crc_en  <= 1'b1;  end 							
                            COMD_DANID		:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= 16'd0; crc_en  <= 1'b1;  end 						
                            COMD_FREQCTRL	:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= 16'd0; crc_en  <= 1'b1;  end 					
                            COMD_ANTISEL	:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= 16'd0; crc_en  <= 1'b1;  end 						
                            COMD_WORKMODE 	:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= 16'd0; crc_en  <= 1'b1;  end 					
                            COMD_AGC		:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= 16'd0; crc_en  <= 1'b1;  end 						
                            COMD_ADCESRC	:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= 16'd0; crc_en  <= 1'b1;  end 						
                            COMD_REDUCT		:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= 16'd0; crc_en  <= 1'b1;  end 						
                            COMD_UARTLOOP	:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= 16'd0; crc_en  <= 1'b1;  end 					
                            COMD_RDBACKPAR	:  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= 16'd0; crc_en  <= 1'b1;  end 					
                        //    COMD_TEST	    :  begin state  <= FRAME_LEN; cmd_type <= fifo_dout; frame_cnt <= 16'd0; crc_en  <= 1'b1;  end 					
							default         :  begin state  <= FRAME_H1  ; cmd_type <= 8'd0     ; frame_cnt <= 16'd0; crc_en  <= 1'b0;  end 	
							endcase 
						end else if(~fifo_empty)begin 
						    fifo_rd_en          <= 1'b1         ;
							state		        <= state		;
							crc_en              <= 1'b0;
						end
						else begin
					    	fifo_rd_en          <= 1'b0         ;
							crc_en              <= 1'b0         ;
							state		        <= state		;
							frame_cnt	        <= frame_cnt	;
							cmd_type            <= cmd_type     ; 
						end
					end
					
				WR_HCMD	 : begin				                    //产生透传包的帧头和帧命令
				       ///////////////////
					    pass_flag           <= 1'b1             ;
						crc_en              <= 1'b0             ; 
				        if(wrht_cnt>=3)begin 
						    state        <= FRAME_LEN             ;
							wrht_cnt     <= 3'd0                  ;
							buffer_wr_en <= 1'b0	              ;
						end else begin 
						    state        <= WR_HCMD               ; 
							wrht_cnt     <= wrht_cnt  + 1'b1      ;
							buffer_wr_en <= 1'b1	              ;
						end 
                        //////////////////
						if(wrht_cnt == 3'd0)
						    buffer_din   <=  FRAME_HEART;
						else if(wrht_cnt == 3'd1)
						    buffer_din   <=  FRAME_HEART;
						else 
						    buffer_din   <=  COMD_YW;
						///////////////////////////
				        end 
					
				FRAME_LEN	 : begin	//4'd4,接收命令
						if(fifo_rd_en) begin				//读取一个字节的数据
						     fifo_rd_en       <=  1'b0                  ;
						     fram_size        <=  fifo_dout             ;
						     state            <=  FRAME_DATA            ;
                             crc_en           <=  1'b1                  ;                             
							 crc_din          <=  fifo_dout             ;	
						     if(pass_flag)begin
                                buffer_din      <=  fifo_dout           ;
                                buffer_wr_en    <=  1'b1	            ;	
							 end else begin                             
                                buffer_wr_en    <=  1'b0	            ;
							 end 
					    end else if(~fifo_empty)begin 
						    fifo_rd_en          <= 1'b1                 ;
							state		        <= state		        ;
							crc_en              <=  1'b0                ; 
						end
						else begin 
					    	fifo_rd_en          <=  1'b0                ;
						    crc_en              <=  1'b0                ; 
							state		        <= state				;					
							fram_size	        <= fram_size 			;
                            buffer_wr_en        <=  1'b0	            ;							
					    end 
						end 				
				FRAME_DATA	 : begin	                            //获取有效数据
						if(fifo_rd_en)begin			
                            fifo_rd_en       <=  1'b0	               ;								
						    if(pass_flag)begin
							     if(frame_cnt >= (fram_size -16'd1)) begin
							     	 state			<= FRAME_CRC						;
							     	 frame_cnt		<= frame_cnt + 1'b1					;
									 crc_lock       <= fifo_dout                        ;   //获取sum值
                                     crc_en         <= 1'b0                             ;  
									 buffer_wr_en   <= 1'b0	                            ;	
									 buffer_din     <= fifo_dout                        ;	
							     end
							     else begin
							     	 state			<= state							;
							     	 frame_cnt		<= frame_cnt + 1'b1        			;
									 buffer_wr_en   <= 1'b1	                            ;	
									 buffer_din     <= fifo_dout                        ;	
                                     crc_en         <= 1'b1                             ;                             
							         crc_din        <= fifo_dout                        ;										 
							     end
							end else begin 
							     if(frame_cnt >= (fram_size -16'd1)) begin
							     	 state			<= FRAME_CRC						;
									 crc_lock       <= fifo_dout                        ;   //获取sum值
                                     crc_en         <= 1'b0                             ;  
							     	 frame_cnt		<= frame_cnt + 1'b1					;
							     end
							     else begin
							     	 state			<= state							;
							     	 frame_cnt		<= frame_cnt + 1'b1					;
                                     crc_en         <= 1'b1                             ;                             
							         crc_din        <= fifo_dout                        ;	
									 case(frame_cnt)
									 16'd0 :  begin o_frm_dat1   <=  fifo_dout; end 
									 16'd1 :  begin o_frm_dat2   <=  fifo_dout; end 
									 16'd2 :  begin o_frm_dat3   <=  fifo_dout; end 
									 16'd3 :  begin o_frm_dat4   <=  fifo_dout; end 
									 16'd4 :  begin o_frm_dat5   <=  fifo_dout; end 
									 16'd5 :  begin o_frm_dat6   <=  fifo_dout; end 
									 16'd6 :  begin o_frm_dat7   <=  fifo_dout; end 
									 16'd7 :  begin o_frm_dat8   <=  fifo_dout; end 
									 16'd8 :  begin o_frm_dat9   <=  fifo_dout; end 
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
				       end 
					   else if(~fifo_empty)begin
                            buffer_wr_en        <= 1'b0         ;	
                            crc_en              <= 1'b0         ; 							
						    fifo_rd_en          <= 1'b1         ;
							state		        <= state		;
					   end
					   else begin 
					        fifo_rd_en          <=  1'b0 	    ;	
							state				<= state		;
							frame_cnt			<= frame_cnt	;
                            crc_lock	        <= crc_lock	    ;								
					        buffer_wr_en        <= 1'b0         ;	
						    crc_en              <=  1'b0        ; 
                       end 					   
					   //////////////////		
					end 	
				FRAME_CRC	 : begin	                                  //4'd13,校验和
				       /////////////////////////////////
					   //////////////////////////////
					   if(pass_flag)begin 
					        if(crc_lock != crc_out[7:0])begin
				                buffer_rst     <= 1'b1             ;
                                state		   <= FRAME_WAIT0	   ;	//等待复位生效		
                                pass_flag      <= 1'b0             ; 
                                o_frame_error  <= 1'b1             ;								
					        end else if(crc_lock == crc_out[7:0])begin
                                state		   <= FRAME_TAIL	   ;	//跳转到写帧尾		
								pass_flag      <= 1'b0             ; 
								o_frame_done   <= 1'b1             ;
							    o_cmd_type     <= cmd_type         ;
                            end	else begin
                                o_frame_error  <= 1'b0             ;							
                                o_frame_done   <= 1'b0             ;							
							    state          <= state            ;
                            end 							
					   end else begin
					        state    <= STCRC_RST;
				            if(crc_lock == crc_out[7:0])begin 
					            o_cmd_type    <= cmd_type;
					            o_frame_done  <= 1'b1;
					        end else if(crc_lock != crc_out[7:0])begin 
					            o_frame_error  <= 1'b1;
					        end else begin 
					            o_frame_done   <= 1'b0;
					            o_frame_error  <= 1'b0;
					        end 
					   end
				       /////////////////////////////
                       end	
                FRAME_WAIT0: begin 
                       o_frame_error  <= 1'b0             ;							
                       o_frame_done   <= 1'b0             ;	
				       if(wait0_cnt >=  4'd7)begin 
					        wait0_cnt      <= 4'd0 ;
				            buffer_rst     <= 1'b0 ;                           //reset finish
							state          <= FRAME_H1   ;                      //跳转帧头
				       end else begin
					        wait0_cnt      <= wait0_cnt + 1'b1;
					        state          <= state;
					   end 
					   end 
			    FRAME_TAIL: begin                                              //透传包写帧尾
                        o_frame_error  <= 1'b0             ;							
                        o_frame_done   <= 1'b0             ;	
						
						if(wrht_cnt>=3'd5)begin
							state         <= RD_FIFO               ;
							wrht_cnt      <= 3'd0                  ;
							buffer_wr_en  <= 1'b0	               ;
							o_pass_start  <= 1'b0                  ; 
						end
						else if(wrht_cnt==3'd4)begin
							state         <= state                 ;
							wrht_cnt      <= wrht_cnt+1            ;
							buffer_wr_en  <= 1'b0	               ;
							o_pass_start  <= 1'b0                  ; 
						end
				        else if(wrht_cnt==3'd3)begin 
						    state         <= state                 ;
							wrht_cnt      <= wrht_cnt+1'b1         ;
							buffer_wr_en  <= 1'b0	               ;
							o_pass_start  <= 1'b1                  ; 
						end else begin 
						    state        <= state                  ; 
							wrht_cnt     <= wrht_cnt  + 1'b1       ;
							buffer_wr_en <= 1'b1	               ;
							o_pass_start <= 1'b0                   ; 
						end 						
						
						if(wrht_cnt == 3'd0)
						    buffer_din   <=  crc_out[7:0];
						else if(wrht_cnt == 3'd1)
						    buffer_din   <=  8'haa ;
						else if(wrht_cnt == 3'd2)
						    buffer_din   <=  8'haa ;
				        end 
				RD_FIFO	: begin	                                          //读取校验后的透传数
				        o_pass_start  <= 1'b0                       ; 
						if(buffer_empty == 1'b1) begin			          //缓存空间数据读取完毕
							state		 	<= FRAME_H1		        ;
							o_pass_end  	<= 1'd1			        ;	  //422接收协议数据包被读取完毕
						end else begin                              
							state		 	<= state		        ;
							o_pass_end 	    <= 1'b0     	        ;
						end
					    end
				STCRC_RST	: begin	                                          //crc模块复位
				        o_pass_start  <= 1'b0                       ; 
						if(wrht_cnt >= 7) begin			          //复位crc模块时间
							state		 	<= FRAME_H1		        ;
							wrht_cnt  	    <= 3'd0			        ;	 
						end else begin                              
							state		 	<= state		        ;
							wrht_cnt 	    <= wrht_cnt + 1'b1       ;
						end
					    end
			default: begin
					state				<= FRAME_H1	    ;
					frame_cnt			<= 16'd0        ;
					cmd_type			<= 8'd0	        ;
					buffer_rst			<= 1'b0	        ;
					buffer_din			<= 8'd0	        ;
					buffer_wr_en		<= 1'b0	        ;
					o_frame_done		<= 1'b0         ;
                    crc_lock	        <= crc_lock	    ;	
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
		else if(state==RD_FIFO || state==STCRC_RST || buffer_rst==1'b1)
		    crc_rst  <= 1'b1;
		else 
		    crc_rst  <= 1'b0; 
//#####################422接收协议数据缓存####################//	
   update_buffer update_buffer_inst (
    .clk						(i_clk_10M			),	// input wire clk
    .srst						(buffer_rst			),	// input wire srst
    .din						(buffer_din			),	// input wire [7 : 0] din
    .wr_en						(buffer_wr_en		),  // input wire wr_en
    .rd_en						(buffer_rd_en		),  // input wire rd_en
    .dout						(buffer_dout		),	// output wire [7 : 0] dout
    .full						(buffer_full		),	// output wire full
    .empty						(buffer_empty		)  	// output wire empty
   );
	
	assign buffer_rd_en    = (state== RD_FIFO)? ~buffer_empty : 1'b0 	;	//422接收协议驱动读取422接收协议数据
	assign o_ywdata        = buffer_dout ;     //consider
    assign o_ywdata_valid  = buffer_rd_en;
	// assign o_passdata_rdy  = (state== RD_FIFO )? 1'b1 : 1'b0;  //进入读数据状态
//##########################################################	

endmodule
