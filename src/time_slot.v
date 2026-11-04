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
								 
(*mark_debug="true"*)   input    wire                 i_slot_start           ,   // as master slot enbale signal 
(*mark_debug="true"*)  	input    wire                 i_dac_start            ,
(*mark_debug="true"*)  	input    wire                 i_dac_end              ,
(*mark_debug="true"*)   output   reg                  o_slot_txen            ,   // mster tx enbale 
(*mark_debug="true"*)  	output   reg                  o_dac_rdy              ,   //在接收到ADC的报文后多长时间进行发送

	
    ////9361 rx tx enbale 
(*mark_debug="true"*)  	output  reg                  o_txnrx                ,
(*mark_debug="true"*)  	output  reg                  o_enable               ,
	////ad ouput  rx tx tri state sw
(*mark_debug="true"*)  	output  reg                  o_sw_ctrl              ,	////anti rx tx sw 
(*mark_debug="true"*) 	output  reg                  o_tr_sw_rx             ,        //    active low
(*mark_debug="true"*) 	output  reg                  o_tr_sw_tx                    //      active low
    );
///////////////////////////////////////////////////////////
/////////////////slave/////////////////////////////////////
`ifdef  slave
 // parameter   dly_time         =  10000    ;   //0.1ms   接收结束后等待100us再发送数据
 wire [31:0] dly_time;
    vio_0 vio_0                                    
	(                                                      
    .clk                            (  i_clk        ),
    .probe_out0                     (  dly_time     )

    ); 
(*mark_debug="true"*)  reg[3:0]     sw_st;
//reg[15:0]    delay_cnt;
(*mark_debug="true"*)  reg[31:0]    tx_cnt_p;
//reg[31:0]    tx_cnt_frm;
always@(posedge i_clk)   
begin
    if(i_rst)begin 
	    sw_st        <= 3'd0;
	    o_txnrx      <= 1'b0;
	    o_enable     <= 1'b1;
	    o_sw_ctrl    <= 1'b0;
		tx_cnt_p     <= 0   ;
		o_slot_txen  <= 1'b0;
		o_dac_rdy    <= 1'b0;		
	 	o_tr_sw_rx   <= 1'b0;    //active low  default rx state 
	    o_tr_sw_tx   <= 1'b1;		
		
	end else begin 
	    case(sw_st)
		    3'd0: begin 		 
		        if(i_dac_start)begin 
				    sw_st       <= 3'd1;
	                o_txnrx     <= 1'b1;     //tx enable 
	                o_enable    <= 1'b0;     //tx enable 
	                o_sw_ctrl   <= 1'b1;     //tx enable 
                    o_dac_rdy   <= 1'b0;	
	 	            o_tr_sw_rx  <= 1'b1;    //close rx 
					o_tr_sw_tx  <= 1'b1;							  
				end else begin 
				    sw_st       <= sw_st;
	                o_txnrx     <= 1'b0;
	                o_enable    <= 1'b1;
	                o_sw_ctrl   <= 1'b0;
					o_dac_rdy   <= 1'b0;
					o_tr_sw_rx  <= 1'b0;    //active low  default rx state 
					o_tr_sw_tx  <= 1'b1;	
		   		end 
		    end 
			3'd1: begin 
		        if(tx_cnt_p>= dly_time-1)begin 
				    sw_st        <= 3'd2;
				    tx_cnt_p     <= 0;
					o_dac_rdy    <= 1'b1;            //延时100us后发送
				end else if(tx_cnt_p>= dly_time-150)begin                      //等待15us，启动发送
				    tx_cnt_p     <= tx_cnt_p + 1;
					o_tr_sw_rx   <= 1'b1;     
					o_tr_sw_tx   <= 1'b0;	//active tx
				end else begin 
				    sw_st        <= sw_st;
					tx_cnt_p     <= tx_cnt_p + 1;
				end 
		    end 
			3'd2: begin 
		        if(i_dac_end)begin       //这里需要做超时处理吗？如果没有回复包就卡死了，所以此时是要产生心跳报文的，这里的逻辑稍后处理，就是确保会产生该信号
				    sw_st       <= 3'd3; 
					tx_cnt_p    <= 0;
				end else begin 
				    sw_st       <= sw_st; 
					tx_cnt_p    <= tx_cnt_p + 1'b1;
			    end 
		    end 			  
			3'd3: begin 
		        if(tx_cnt_p>= 250)begin       //这里需要做超时处理吗？如果没有回复包就卡死了，所以此时是要产生心跳报文的，这里的逻辑稍后处理，就是确保会产生该信号
				    sw_st       <= 3'd0; 
					o_dac_rdy   <= 1'b0;
					tx_cnt_p    <= 0;
	                o_txnrx     <= 1'b0;
	                o_enable    <= 1'b1;
	                o_sw_ctrl   <= 1'b0;
	                o_tr_sw_rx  <= 1'b0;    //active low  default rx state 
	                o_tr_sw_tx  <= 1'b1;
				end else if(tx_cnt_p>= 100) begin   //wait 1us 
				    sw_st       <= sw_st; 
	                o_tr_sw_tx  <= 1'b1;
					tx_cnt_p    <= tx_cnt_p+ 1;
				end else begin 
				    sw_st       <= sw_st; 
					tx_cnt_p    <= tx_cnt_p + 1'b1;
			    end 
		    end 			    
	        default: begin    //从设备默认全为接收
	            sw_st        <= 3'd0;
	            o_txnrx      <= 1'b0;
	            o_enable     <= 1'b1;
	            o_sw_ctrl    <= 1'b0;
			    tx_cnt_p     <= 0   ;
			    o_tr_sw_rx   <= 1'b0;    //active low  default rx state 
			    o_tr_sw_tx   <= 1'b1;	
		    end 
		endcase 
	end 
end 
   


`else 
///////////////////////////////////////////////////////////
/////////////////master///////////////////////////////////////////////////////////////////////////////////////////////
/////////////////master////////////////////////////////////
parameter   gap_time         =  9900     ;   //0.032ms
parameter   rxtx_time        =  90100    ;   //0.968ms
parameter   perother_time    =  600000    ;   //6ms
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
	 //   o_tr_sw       <=  1'b0;
	 	o_tr_sw_rx     <= 1'b1;
	    o_tr_sw_tx     <= 1'b1;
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
	 	            o_tr_sw_rx     <= 1'b1;
	                o_tr_sw_tx     <= 1'b0;		//active tx trsw		  
                end else begin 
	                slot_st       <=  4'd0;
	                o_txnrx       <=  1'b0;
	                o_enable      <=  1'b0;
	                o_sw_ctrl     <=  1'b0;
	 	            o_tr_sw_rx     <= 1'b1;
	                o_tr_sw_tx     <= 1'b1;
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
					o_tr_sw_rx    <=  1'b0;  //active rx
				end else if(slot_cnt >= rxtx_time-150)begin
   				    o_tr_sw_tx    <=  1'b1;             //close tx trsw when no i_dac_end
					slot_cnt      <= slot_cnt + 1'b1;
                end else if(i_dac_end)begin 
				    slot_cnt      <= slot_cnt+ 1;
					slot_st       <= slot_st;	
	                o_txnrx       <=  1'b0;
	                o_enable      <=  1'b1;
	                o_sw_ctrl     <=  1'b0;
	                o_tr_sw_tx    <=  1'b1;  //close tx trsw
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
				if(slot_cnt >= rxtx_time-1)begin 
				    slot_cnt      <=  0;
					slot_st       <=  4'd5;	
	                o_txnrx       <= 1'b1;              //tx enable 
	                o_enable      <= 1'b0;              //tx enable 
	                o_sw_ctrl     <= 1'b1;              //tx enable 
					o_tr_sw_tx    <=  1'b0;            //active  tx 
                end else if(slot_cnt >= rxtx_time-150)begin    //go rx1 gap
					o_tr_sw_rx    <=  1'b1;            //close rx
					slot_cnt      <= slot_cnt + 1'b1;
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
                if(slot_cnt >= rxtx_time-1)begin    //go rx1 gap
				    slot_cnt      <=  0;
					slot_st       <=  4'd7;	
	                o_txnrx       <=  1'b0;
	                o_enable      <=  1'b1;
	                o_sw_ctrl     <=  1'b0;
	                o_tr_sw_rx       <=  1'b0;  //active rx
                end else if(slot_cnt >= rxtx_time-150)begin    //go rx1 gap
					o_tr_sw_tx    <=  1'b1;            //close tx
					slot_cnt      <= slot_cnt + 1'b1;
                end else if(i_dac_end)begin 
				    slot_cnt      <= slot_cnt+ 1;
					slot_st       <= slot_st;	
	                o_txnrx       <=  1'b0;
	                o_enable      <=  1'b1;
	                o_sw_ctrl     <=  1'b0;
	                o_tr_sw_tx    <=  1'b1;  //close tx trsw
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
	                o_tr_sw_tx     <=  1'b1;    //active high
                end else  if(slot_cnt >= rxtx_time-150)begin    //go rx1 gap
					o_tr_sw_rx    <=  1'b1;            //close rx
					slot_cnt      <= slot_cnt + 1'b1;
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
	       //     o_tr_sw       <=  1'b0;
		        slot_cnt      <=  0;
		        o_slot_txen   <=  1'b0;		  
		    end 
		endcase 
	end   
end 


`endif 
endmodule
