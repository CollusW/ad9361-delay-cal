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
`define     slave   
module time_slot (
	input 	wire				 i_clk			     	,	//  100MHz
	input	wire				 i_rst					,   //
								 
    input   wire                 i_slot_start           ,   // as master slot enbale signal 
(*mark_debug="true"*)    output  reg                  o_slot_txen            ,   // mster tx enbale 
(*mark_debug="true"*)     output  reg                  o_tx_rdy               ,
	
    ////9361 rx tx enbale 
	output  reg                  o_txnrx                ,
	output  reg                  o_enable               ,
	////ad ouput  rx tx tri state sw
	output  reg                  o_sw_ctrl              ,   // 0: rx   1: tx
	////anti rx tx sw 
	output  reg                  o_tr_sw                    // 0: rx    1:tx 
    );
///////////////////////////////////////////////////////////
/////////////////slave/////////////////////////////////////
`ifdef  slave
parameter   delay_time   =  1000  ;    //发送开关打开状态延时10us   

//发送时隙后面要做修改，从第一个收到的帧开始启动时隙控制，然后再发送时隙再将422发送过来的数据进行发送

///////////////////////////////////////////////////////////
/////////////////master////////////////////////////////////
parameter   gap_time         =  3200     ;   //0.032ms
parameter   frm_tx_time      =  44000    ;   //560000ns = 560us 
parameter   rxtx_time        =  96800    ;   //0.968ms
parameter   perother_time    =  600000   ;   //6ms
(*mark_debug="true"*)reg[3:0]    slot_st;
(*mark_debug="true"*)reg[31:0]   slot_cnt;
(*mark_debug="true"*)reg         slot_start_r;

always@(posedge i_clk)   
begin
    if(i_rst)begin 
        slot_start_r   <= 1'b0;
	end else begin
	    slot_start_r   <= i_slot_start;
	end 
end 


always@(posedge i_clk)   
begin
    if(i_rst)begin 
	    slot_st       <=  4'd0;
	    o_txnrx       <=  1'b0;
	    o_enable      <=  1'b0;
	    o_sw_ctrl     <=  1'b0;
	    o_tr_sw       <=  1'b0;
		slot_cnt      <=  0;
		o_slot_txen   <=  1'b0;
		o_tx_rdy      <=  1'b0;
	end else begin 
	    case(slot_st)
		 4'd0:begin //rx1 gap1  level 			
	                  o_txnrx       <= 1'b0;              //rx enable 
	                  o_enable      <= 1'b1;              //rx enable 
	                  o_sw_ctrl     <= 1'b0;              //rx enable 
	                  o_tr_sw       <= 1'b0;	          //rx enable 			 
                      o_tx_rdy      <= 1'b0;	
		              slot_cnt      <=  0;					  
                  if(~slot_start_r&i_slot_start)begin     //启动从设备时隙  //只在初始化产生一次
                      slot_st       <= 4'd11;	
                  end else begin 
			     	  slot_st       <= slot_st;	
                  end 				  
                  				  
		      end 
		  4'd11: begin  //增加延时，对齐时隙
		           if(slot_cnt >= frm_tx_time-1)begin  //go tx
				       slot_st       <= 4'd3;	
				       slot_cnt      <= 0;		
	                   o_txnrx       <= 1'b1;              //tx enable 
	                   o_enable      <= 1'b0;              //tx enable 
	                   o_sw_ctrl     <= 1'b1;              //tx enable 
	                   o_tr_sw       <= 1'b1;	           //tx enable 	
				   end else begin
				       slot_st       <= slot_st;
					   slot_cnt      <= slot_cnt+ 1'b1;
				   
				   end 
              end 		  
		  ///////////////////DAN1 r1x and tx1 slot///////////////
          4'd1: begin    //rx1  gap 
                  if(slot_cnt >= gap_time-1)begin     //go rx1  
				      slot_cnt      <= 0;
					  slot_st       <= 4'd2;	
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
          4'd2: begin   //rx1
                  if(slot_cnt >= rxtx_time-1)begin    //go tx1 gap
				      slot_cnt      <=  0;
					  slot_st       <=  4'd3;	
	                  o_txnrx       <=  1'b1;              //tx enable 
	                  o_enable      <=  1'b0;              //tx enable 
	                  o_sw_ctrl     <=  1'b1;              //tx enable 
	                  o_tr_sw       <=  1'b1;	           //tx enable 
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
          4'd3: begin    //tx1  gap 
                  if(slot_cnt >= gap_time-1)begin     //go tx1  
				      slot_cnt      <= 0;
					  slot_st       <= 4'd4;	
					  o_tx_rdy      <=  1'b1;
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
          4'd4: begin   //tx1
                  if(slot_cnt >= rxtx_time-1)begin    //go rx2 gap
				      slot_cnt      <=  0;
					  slot_st       <=  4'd5;	
	                  o_txnrx       <= 1'b0;              //rx enable 
	                  o_enable      <= 1'b1;              //rx enable 
	                  o_sw_ctrl     <= 1'b0;              //rx enable 
	                  o_tr_sw       <= 1'b0;	          //rx enable 
					  o_tx_rdy      <=  1'b0;
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
		  ///////////////////DAN2 tx and rx slot///////////////
          4'd5: begin    //rx2  gap 
                  if(slot_cnt >= gap_time-1)begin     //go rx2  
				      slot_cnt      <= 0;
					  slot_st       <= 4'd6;	
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
          4'd6: begin   //rx2
                  if(slot_cnt >= rxtx_time-1)begin    //go tx2 gap
				      slot_cnt      <=  0;
					  slot_st       <=  4'd7;	
	                  o_txnrx       <=  1'b1;              //tx enable 
	                  o_enable      <=  1'b0;              //tx enable 
	                  o_sw_ctrl     <=  1'b1;              //tx enable 
	                  o_tr_sw       <=  1'b1;	           //tx enable 
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
          4'd7: begin    //tx2  gap 
                  if(slot_cnt >= gap_time-1)begin     //go tx2  
				      slot_cnt      <= 0;
					  slot_st       <= 4'd8;	
					  o_tx_rdy      <=  1'b1;
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
          4'd8: begin   //tx2
                  if(slot_cnt >= rxtx_time-1)begin    //go tx2 gap
				      slot_cnt      <=  0;
					  slot_st       <=  4'd9;	
	                  o_txnrx       <=  1'b0;
	                  o_enable      <=  1'b1;
	                  o_sw_ctrl     <=  1'b0;
	                  o_tr_sw       <=  1'b0;
					  o_tx_rdy      <=  1'b0;
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
          /////////////////////other time slot///////////////
          4'd9: begin   //other 
                  if(slot_cnt >= perother_time-1)begin    //other
				      slot_cnt      <=  0;
					  slot_st       <=  4'd1;	
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 	
         			  
          default: begin    //复位后进入接收状态
	               slot_st       <=  4'd0;
	               o_txnrx       <=  1'b0;
	               o_enable      <=  1'b1;
	               o_sw_ctrl     <=  1'b0;
	               o_tr_sw       <=  1'b0;
		           slot_cnt      <=  0;	  
		  end 
		  endcase 
	end   
end 




`else 
///////////////////////////////////////////////////////////
/////////////////master////////////////////////////////////
parameter   gap_time         =  3200     ;   //0.032ms
parameter   rxtx_time        =  96800    ;   //0.968ms
parameter   perother_time    =  600000   ;   //6ms
(*mark_debug="true"*)reg[3:0]    slot_st;
(*mark_debug="true"*)reg[31:0]   slot_cnt;
(*mark_debug="true"*)reg         slot_start_r;

always@(posedge i_clk)   
begin
    if(i_rst)begin 
        slot_start_r   <= 1'b0;
	end else begin
	    slot_start_r   <= i_slot_start;
	end 
end 


always@(posedge i_clk)   
begin
    if(i_rst)begin 
	    slot_st       <=  4'd0;
	    o_txnrx       <=  1'b0;
	    o_enable      <=  1'b0;
	    o_sw_ctrl     <=  1'b0;
	    o_tr_sw       <=  1'b0;
		slot_cnt      <=  0;
		o_slot_txen   <=  1'b0;
	end else begin 
	    case(slot_st)
		4'd0: begin
                  if(slot_start_r)begin    //tx1 ga1  level 
	                  slot_st       <= 4'd1;	    			      
	                  o_txnrx       <= 1'b1;              //tx enable 
	                  o_enable      <= 1'b0;              //tx enable 
	                  o_sw_ctrl     <= 1'b1;              //tx enable 
	                  o_tr_sw       <= 1'b1;	          //tx enable 					  
                  end else begin 
	                  slot_st       <=  4'd0;
	                  o_txnrx       <=  1'b0;
	                  o_enable      <=  1'b0;
	                  o_sw_ctrl     <=  1'b0;
	                  o_tr_sw       <=  1'b0;
		              slot_cnt      <=  0;
		              o_slot_txen   <=  1'b0;
                  end 				  
		      end 
		  ///////////////////DAN1 tx and rx slot///////////////
          4'd1: begin    //tx1  gap 
                  if(slot_cnt >= gap_time-1)begin     //go tx1  
				      slot_cnt      <= 0;
					  slot_st       <= 4'd2;	
					  o_slot_txen   <= 1'b1;
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
          4'd2: begin   //tx1
		          o_slot_txen   <= 1'b0;
                  if(slot_cnt >= rxtx_time-1)begin    //go rx1 gap
				      slot_cnt      <=  0;
					  slot_st       <=  4'd3;	
	                  o_txnrx       <=  1'b0;
	                  o_enable      <=  1'b1;
	                  o_sw_ctrl     <=  1'b0;
	                  o_tr_sw       <=  1'b0;
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
          4'd3: begin    //rx1  gap 
                  if(slot_cnt >= gap_time-1)begin     //go rx1  
				      slot_cnt      <= 0;
					  slot_st       <= 4'd4;	
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
          4'd4: begin   //rx1
                  if(slot_cnt >= rxtx_time-1)begin    //go rx1 gap
				      slot_cnt      <=  0;
					  slot_st       <=  4'd5;	
	                  o_txnrx       <= 1'b1;              //tx enable 
	                  o_enable      <= 1'b0;              //tx enable 
	                  o_sw_ctrl     <= 1'b1;              //tx enable 
	                  o_tr_sw       <= 1'b1;	          //tx enable 	
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
		  ///////////////////DAN2 tx and rx slot///////////////
          4'd5: begin    //tx2  gap 
                  if(slot_cnt >= gap_time-1)begin     //go tx2  
				      slot_cnt      <= 0;
					  slot_st       <= 4'd6;	
					  o_slot_txen   <= 1'b1;
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
          4'd6: begin   //tx2
		          o_slot_txen   <= 1'b0;
                  if(slot_cnt >= rxtx_time-1)begin    //go rx2 gap
				      slot_cnt      <=  0;
					  slot_st       <=  4'd7;	
	                  o_txnrx       <=  1'b0;
	                  o_enable      <=  1'b1;
	                  o_sw_ctrl     <=  1'b0;
	                  o_tr_sw       <=  1'b0;
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
          4'd7: begin    //rx2  gap 
                  if(slot_cnt >= gap_time-1)begin     //go rx2  
				      slot_cnt      <= 0;
					  slot_st       <= 4'd8;	
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
          4'd8: begin   //rx2
                  if(slot_cnt >= rxtx_time-1)begin    //go rx2 gap
				      slot_cnt      <=  0;
					  slot_st       <=  4'd9;	
	                  o_txnrx       <=  1'b0;
	                  o_enable      <=  1'b1;
	                  o_sw_ctrl     <=  1'b0;
	                  o_tr_sw       <=  1'b0;
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 
          /////////////////////other time slot///////////////
          4'd9: begin   //other 
                  if(slot_cnt >= perother_time-2)begin    //other
				      slot_cnt      <=  0;
					  slot_st       <=  4'd0;	
                  end else begin 
				      slot_cnt      <= slot_cnt+ 1;
					  slot_st       <= slot_st;	
                  end 				  
		      end 	
         			  
          default: begin 
	               slot_st       <=  4'd0;
	               o_txnrx       <=  1'b0;
	               o_enable      <=  1'b0;
	               o_sw_ctrl     <=  1'b0;
	               o_tr_sw       <=  1'b0;
		           slot_cnt      <=  0;
		           o_slot_txen   <=  1'b0;		  
		  end 
		  endcase 
	end   
end 


















`endif 
endmodule
