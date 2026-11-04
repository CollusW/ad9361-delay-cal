`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2026/7/7 15:26:24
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


module m_per_pak(
	input 	wire				i_clk		            ,
	input	wire				i_rst					,
    input   wire                i_dm_frm_done            ,

(*mark_debug="true"*)    input   wire                i_pak_data_en           ,
(*mark_debug="true"*)	 output  wire   [7:0]        o_pak_data              ,
(*mark_debug="true"*)    output  wire 		         o_pak_rdy       			//透传包读取开始

    );
	


wire[16*8-1:0]   inner_pro      ={8'he4,8'he4,8'hfA,8'h0A,8'hFF,8'hFF,8'hFF,8'hFF,8'hFF,8'hFF,8'hFF,8'hFF,8'hFF,8'h24,8'haa,8'haa};
reg[7:0]         inner_pro_1[15:0];

genvar j;
generate  for(j=0;j<=15;j=j+1) 
always@(posedge i_clk)
     if(i_rst)begin 
         inner_pro_1[j]   <= 8'd0;
	 end else 
	 begin     	
	     inner_pro_1[j]    <= inner_pro[(16-j)*8-1:(15-j)*8];	
	 end 
endgenerate

(*mark_debug="true"*)reg[31:0]    time_cnt;
(*mark_debug="true"*)reg          r_dm_frm_done;
(*mark_debug="true"*)reg          tx_start;

always@(posedge i_clk)
     if(i_rst) 
         r_dm_frm_done   <= 1'b0;
	 else 
	     r_dm_frm_done   <= i_dm_frm_done;

localparam    PER_TIME  = 50_000_000 ;    //500ms  
//localparam    PER_TIME  = 100 ;    //500ms  
		 
always@(posedge i_clk)
     if(i_rst) 
	     time_cnt  <= 0;
	 else if(r_dm_frm_done)
	     time_cnt  <= 0;
     else if(time_cnt >= PER_TIME-1) //500ms
         time_cnt  <= 0;
	 else 
	     time_cnt   <= time_cnt + 1'b1;
always@(posedge i_clk)
     if(i_rst) 
         tx_start <= 1'b0;
	 else if(time_cnt >= PER_TIME-1)
	     tx_start <= 1'b1;
	 else 
	     tx_start <= 1'b0;


(*mark_debug="true"*)reg          data_en;
(*mark_debug="true"*)reg[7:0]     data    ;
(*mark_debug="true"*)reg[7:0]     data_cnt;
(*mark_debug="true"*)reg          wr_end;
		    
always@(posedge i_clk)
     if(i_rst)begin 
		 data_en     <= 1'b0;
		 data_cnt    <= 8'd0;
	 end else if(data_cnt >= 8'd15)begin
		 data_en     <= 1'b0;
		 data_cnt    <= 8'd0;
	 end else if(tx_start)begin 
	     data_en     <= 1'b1;
         data_cnt    <= data_cnt + 1'b1;
	 end else if(data_cnt>=8'd1)
         data_cnt    <= data_cnt + 1'b1;	    
 
always@(posedge i_clk)
     if(i_rst)begin 
		data        <= 8'd0;
     end else begin 
		data        <=  inner_pro_1[data_cnt];
     end 


      	 
wire   full;
wire   empty;

always@(posedge i_clk)
     if(i_rst) 
	     wr_end <= 1'b0;
	 else if(empty)
	     wr_end <= 1'b0;
     else if(data_cnt >= 8'd15)
         wr_end <= 1'b1;


fifo_pergen_0 fifo_pergen_0_inst 
(
  .clk         (i_clk            ),      // input wire clk
  .srst        (i_rst            ),    // input wire srst
  .din         (data             ),      // input wire [7 : 0] din
  .wr_en       (data_en          ),  // input wire wr_en
  .rd_en       (i_pak_data_en     ),  // input wire rd_en
  .dout        (o_pak_data        ),    // output wire [7 : 0] dout
  .full        (full             ),    // output wire full
  .empty       (empty            )  // output wire empty
);             

assign  o_pak_rdy  = wr_end;


endmodule
