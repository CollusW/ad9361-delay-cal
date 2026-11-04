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
// Description: 要求在时隙读的时候当控制有完整的包则发送送，否则产生心跳报文，就是说每接收一个jz的包，必须在
//               固定时隙发送报文，当slave无综控则发送心跳报文，也可作为测试的判断
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module heart_frame(
	input 	wire				               i_clk    				,	//
	input	wire				               i_rst					,   //
 //   input   wire[7:0]                          i_DANID                  ,   //拦截DANID 1-
																	 
 // (*mark_debug="true"*) output  reg                                o_pass_tx_rdy            ,   //读综控使能标志，数据从i_ywdata_valid出来
 (*mark_debug="true"*) input   wire                               i_slot_tx_rdy            ,   //时隙要开始读包
 // (*mark_debug="true"*) input   wire                               i_passdata_rdy           ,   //综控是否有可读包
 (*mark_debug="true"*) input   wire                               i_ywdata_valid           ,
 (*mark_debug="true"*) input   wire   [7:0]                       i_ywdata                 ,
 (*mark_debug="true"*) input   wire 		                      i_pass_start     		   ,	//透传包读取开始
 (*mark_debug="true"*) input   wire 		                      i_pass_end       		   ,	//透传包读取结束

 (*mark_debug="true"*) output  reg                                o_syw_valid              ,
 (*mark_debug="true"*) output  reg    [7:0]                       o_syw                    ,
 (*mark_debug="true"*) output  reg 		                          o_syw_start      		   ,	//透传包读取开始
 (*mark_debug="true"*) output  reg 		                          o_syw_end     		   , 	//透传包读取结束	
                       input          [31:0]                      time_cnt
    );
	
//##########################################################	
(*mark_debug="true"*)reg[3:0]      fsm_st;     //状态机控制
(*mark_debug="true"*)reg           slot_tx_rdy;
(*mark_debug="true"*)reg           s_heart_en;
(*mark_debug="true"*)reg[7:0]      wait_cnt;
always@(posedge  i_clk)begin 
    if(i_rst)begin 
	    slot_tx_rdy <= 1'b0;
    end else begin 
        slot_tx_rdy <= i_slot_tx_rdy;
	end 
end 

(*mark_debug="true"*)reg[6:0]            addra;
(*mark_debug="true"*)reg[6:0]            addrb;
(*mark_debug="true"*)wire[7:0]           doutb;
wire                 test_frm_end                      ;
(*mark_debug="true"*)   wire                    test_rd_en        ;
(*mark_debug="true"*)	wire[7:0]               test_rd_data      ;
always@(posedge  i_clk)begin 
    if(i_rst)begin 
	    fsm_st          <= 4'd0;
        // o_pass_tx_rdy   <= 1'b0;
        o_syw_valid     <= 1'b0;
        o_syw           <= 8'd0;
        o_syw_start     <= 1'b0;		
        o_syw_end       <= 1'b0;		
		s_heart_en      <= 1'b0;
		///////////////////////////
		addrb           <= 7'd0  ;
		wait_cnt        <= 8'd0  ;
    end else begin 
	//    test_frm_dat5    <= i_DANID;
        case(fsm_st)
		4'd0: begin 
		          o_syw_end       <= 1'b0;
		          addrb           <= 7'd0  ;
		          wait_cnt        <= 8'd0  ;
		        if(~slot_tx_rdy&i_slot_tx_rdy) begin  //此刻发包
		            if(addra >= 7'd126)begin //120+6/3
					    fsm_st        <= 4'd3;      //发综控产生的上一包数据
					    o_syw_start   <= 1'b1;
                    end else begin 	
			    	    fsm_st        <= 4'd1;      //发心跳包
					    o_syw_start   <= 1'b1;
					end 
	                // if(i_passdata_rdy)begin 
			    	    // fsm_st          <= 4'd1;      //发综控包
                        // o_syw_start     <= 1'b1;
                    // end else begin 	
			    	    // fsm_st          <= 4'd2;      //发心跳包
						// o_syw_start     <= 1'b1;
					// end 
                 end else begin 
			         fsm_st <=  fsm_st;     
                 end 
				
		        //  if(~slot_tx_rdy&i_slot_tx_rdy&i_passdata_rdy) begin  //此刻发包
				  // if(i_passdata_rdy) begin  //此刻发包
			     	   // fsm_st          <= 4'd1;      //发综控包
                       // o_syw_start     <= 1'b1;
                  // end else begin 
			          // fsm_st <=  fsm_st;     
                  // end 				  
		     end 
	      4'd1: begin   //生成心跳报文
		            o_syw_start     <= 1'b0;
		            s_heart_en      <= 1'b1;	
				    fsm_st          <= 4'd2;    
		        end
	      4'd2: begin   
		            s_heart_en      <= 1'b0;	
		            if(test_frm_end)begin 
				         fsm_st          <= 4'd0;     
                         o_syw_end       <= 1'b1;
				    end else begin 
				         fsm_st          <= fsm_st            ;
                         o_syw_valid     <= test_rd_en        ;
                         o_syw           <= test_rd_data      ;				 
				    end   
		        end 
            4'd3: begin  
			         /////////////////
					 o_syw_start     <= 1'b0;
 			         /////////////
			        // if(wait_cnt>= 8'd55) begin   //51
			        // if(wait_cnt>= 8'd109) begin   //105
			         if(wait_cnt>= 8'd130) begin   //126
                         wait_cnt        <= 8'd0              ;
						 fsm_st          <= 4'd0              ;
						 addrb           <= 7'd0              ;
						 o_syw_end       <= 1'b1              ;
                     end else begin 
					     fsm_st          <= fsm_st            ;
                         wait_cnt 		 <= wait_cnt + 1'b1   ;	
						 addrb 		     <= addrb + 1'b1      ;	
                     end 
					 //////////////
			      //   if(wait_cnt>= 7'd2 && wait_cnt <= 7'd52) begin   //包总长为51，必须为3的倍数
			       //  if(wait_cnt>= 7'd2 && wait_cnt <= 7'd106) begin   //包总长为105，必须为3的倍数
			         if(wait_cnt>= 7'd2 && wait_cnt <= 7'd127) begin   //包总长为127，必须为3的倍数
                         o_syw_valid     <= 1'b1              ;
                         o_syw           <= doutb             ;
                     end else begin 
                         o_syw_valid    <= 1'b0               ;
                     end    
                 end 		 
           default:begin 
	            fsm_st          <= 4'd0  ;
                // o_pass_tx_rdy   <= 1'b0  ;
                o_syw_valid     <= 1'b0  ;
                o_syw           <= 8'd0  ;
                o_syw_start     <= 1'b0  ;		
                o_syw_end       <= 1'b0  ;		
		        s_heart_en      <= 1'b0  ;
		        addrb           <= 7'd0  ;
		        wait_cnt        <= 8'd0  ;
           end
           endcase 		   
	end 
end 

/////////////DAN综控如果有回复包，则连续发送上一个回复包///////////////////



blk_mem_heart blk_mem_heart_inst (
  .clka    (  i_clk               ),      // input wire clka
  .wea     (  i_ywdata_valid      ),      // input wire [0 : 0] wea
  .addra   (  addra               ),      // input wire [6 : 0] addra
  .dina    (  i_ywdata            ),      // input wire [7 : 0] dina
  .clkb    (  i_clk               ),      // input wire clkb
  .addrb   (  addrb               ),      // input wire [6 : 0] addrb
  .doutb   (  doutb               )       // output wire [7 : 0] doutb
);

always@(posedge  i_clk)begin 
    if(i_rst)begin 
	    addra <= 7'd0;
    end else if(i_pass_start)begin 
        addra <= 7'd0;
	end else if(i_ywdata_valid)
	    addra <= addra + 1'b1;
    else 
	    addra <= addra;
end 

///////////////////////////////for test DAN综控如果一直没有一个回复包，则需要自己产生报文，保证时隙正常运转////////
//for test
(*mark_debug="true"*)   reg                     phy_adc_start_r   ;
(*mark_debug="true"*)   reg                     test_start        ;
(*mark_debug="true"*)   reg                     test_start_r1     ;
(*mark_debug="true"*)   reg                     test_start_r2     ;

wire                 test_data_rdy                     ;
wire                 test_frm_start                    ;

//reg    [7:0]          test_frm_len   = 8'd46           ;  //除帧头和帧尾的长度
//reg    [7:0]          test_frm_len   = 8'd99           ;  //除帧头和帧尾的长度
reg    [7:0]          test_frm_len   = 8'd120           ;  //除帧头和帧尾的长度
wire   [7:0]          test_frm_dat1                    ;
wire   [7:0]          test_frm_dat2                    ;
wire   [7:0]          test_frm_dat3                    ;
wire   [7:0]          test_frm_dat4                    ;
wire   [7:0]          test_frm_dat5                    ;
wire   [7:0]          test_frm_dat6                    ;
wire   [7:0]          test_frm_dat7                    ;
wire   [7:0]          test_frm_dat8                    ;
wire   [7:0]          test_frm_dat9                    ;
wire   [7:0]          test_frm_rsv                     ;
reg    [7:0]          test_cmd_type  = 8'h42           ;


assign test_frm_dat1  = time_cnt[31:24]            ;
assign test_frm_dat2  = time_cnt[23:16]            ;
assign test_frm_dat3  = time_cnt[15:8]             ;
assign test_frm_dat4  = time_cnt[7:0]              ;
assign test_frm_dat5  = 8'hff                      ;
assign test_frm_dat6  = 8'hff                      ;
assign test_frm_dat7  = 8'hff                      ;
assign test_frm_dat8  = 8'hff                      ;
assign test_frm_dat9  = 8'hff                      ;
assign test_frm_rsv   = 8'hff                      ;

always@(posedge  i_clk)begin 
    if(i_rst)begin 
	    phy_adc_start_r <= 1'b0;
		test_start_r1   <= 1'b0;
		test_start_r2   <= 1'b0;
    end else begin 
	    phy_adc_start_r <= s_heart_en;    //确保接收到正确的业务帧再产生反馈业务帧信息，为从时
		test_start_r1   <= phy_adc_start_r;
		test_start_r2   <= test_start_r1;
	end 
end 

//测试状态下，该信号可能需要延时，具体的延时时间由实际测试获取
always@(posedge  i_clk)begin 
    if(i_rst)
	    test_start <= 1'b0;     
    else if(test_start_r1|test_start_r2)
	    test_start <= 1'b1;
	else 
	    test_start <= 1'b0;
end 
/***********************************************************************************************************************
*
*                                    默认数据组包
*
***********************************************************************************************************************/	
frame_resp_par_heart frame_resp_par_inst(
	.i_clk_125M				    (i_clk		       ),	
	.i_clk_10M				    (i_clk		       ),	
	.i_rst					    (i_rst		       ),

	.i_frm_len                  (test_frm_len      ) ,  //除帧头和帧尾的长度
    .i_frm_dat1                 (test_frm_dat1     ) ,
    .i_frm_dat2                 (test_frm_dat2     ) ,
    .i_frm_dat3                 (test_frm_dat3     ) ,
    .i_frm_dat4                 (test_frm_dat4     ) ,
    .i_frm_dat5                 (test_frm_dat5     ) ,
    .i_frm_dat6                 (test_frm_dat6     ) ,
    .i_frm_dat7                 (test_frm_dat7     ) ,
    .i_frm_dat8                 (test_frm_dat8     ) ,
    .i_frm_dat9                 (test_frm_dat9     ) ,
	.i_frm_rsv                  (test_frm_rsv      ) ,
	.i_cmd_type                 (test_cmd_type     ) ,
    .i_frame_en   		        (test_start        ) ,	//一帧正确接收完成
							 
    .i_data_en                  (test_rd_en        ),
	.o_data                     (test_rd_data      ),
    .o_data_rdy                 (test_data_rdy     ),
	.o_frm_start                (test_frm_start    ), // for test 
	.o_frm_end                  (test_frm_end      )  // for test 
    );	
	
	
assign  test_rd_en   = test_data_rdy;
///////////////////////////////////for test  /////////////////////////////////   


endmodule
