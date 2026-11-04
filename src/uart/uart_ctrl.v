//--------------------------------------------------
//-- Title : uart_ctrl
//-- Project : uart_ctrl
//-- File :
//--------------------------------------------------
//-- Author : fuxiaowei
//--Contact : fxw@stdtech.cn
//-- Created : 2020.08.21
//-- Last updatd : 2020.08.21
//-- Synthesizer :
//-- Simulator :
//-- Target :
//--------------------------------------------------
//-- Description ：
// 可以自定义发送波特率, 波特率参数(i_cfg_baud_rate)=i_clk/波特率，大于16, 并且抗毛刺
//--------------------------------------------------
//-- Copyright(c)2020,stdtech. Revision
//--------------------------------------------------
//-- Date : 2020. 08
//-- Modifier : fuxiaowei
//-- Description : 串口控制模块
// Revision 1.0 - File Created
//--------------------------------------------------

`timescale 1ns/1ps

module uart_ctrl#(
parameter    C_JTTER_WIDTH   = 16'd20    //去毛刺判决位宽, 建议设置为波特率参数的1/4
)(
	
input	wire			i_clk					,			// 大于波特率的10倍以上
input	wire			i_rst					,			// 同步复位，高有效

input   wire   			i_uart_rx				,			// 连接外部
output  wire   			o_uart_tx				,			// 连接外部	

// 配置接口
input   wire    [31:0]	i_cfg_baud_rate			,			// baud rate
input   wire            i_cfg_parity_en			,        	// parity  enable
input   wire            i_cfg_parity_even		,			// 0 : odd ,   1 :even
input   wire            i_cfg_stop_sel			,         	// 0 : 1bit stop,    1 : 2bit stop

// 接收中断控制		
input   wire   			i_int_rx_en				,	
input 	wire 			i_int_rx_clear			,
input 	wire 	[15:0]	i_int_rx_threshold		,
input 	wire 	  		i_int_tx_rdy			,
output 	reg   			o_int_tx				,


// 发送中断控制	
input   wire   			i_int_tx_en				,	
input 	wire 			i_int_tx_clear			,
input 	wire 	[15:0]	i_int_tx_threshold		,
input 	wire 	  		i_int_rx_rdy			,
output 	reg   			o_int_rx				,

(* mark_debug = "true" *)input 	 wire 			 i_fifo_rx_rst			,
(* mark_debug = "true" *)input 	 wire 			 i_fifo_tx_rst			,
(* mark_debug = "true" *)input 	 wire 			 i_fifo_rx_rd			,
(* mark_debug = "true" *)output  wire 	 [7:0]	 o_fifo_rx_dout    		,
(* mark_debug = "true" *)input 	 wire 			 i_fifo_tx_wr      		,
(* mark_debug = "true" *)input 	 wire 	 [7:0]	 i_fifo_tx_din     		,  
(* mark_debug = "true" *)output  wire    [12:0]  o_fifo_tx_status    	,   // {fifo_tx_data_count,fifo_tx_pfull,fifo_tx_empty}
(* mark_debug = "true" *)output  wire    [12:0]  o_fifo_rx_status    		// {fifo_rx_data_count,fifo_rx_full,fifo_rx_empty}

    );








//**************************************************************
// rx
//**************************************************************
(* mark_debug = "true" *)wire					user_rx_valid 	  	;
(* mark_debug = "true" *)wire		[7:0]		user_rx_dout      	;
(* mark_debug = "true" *)wire		[1:0]		user_rx_error     	;
(* mark_debug = "true" *)wire 					fifo_rx_full      	;
(* mark_debug = "true" *)wire 					fifo_rx_empty      	;
(* mark_debug = "true" *)wire 		[10:0]		fifo_rx_data_count	;
(* mark_debug = "true" *)reg					int_rx_flag            ;  // 中断标志

// 产生PCIE中断
// 产生中断条件：接收FIFO数据量大于设置的门限值并且中断标志为0
always @(posedge i_clk)
	if(i_rst)
		o_int_rx <= 0;
	else if(fifo_rx_data_count >= i_int_rx_threshold[9:0] && !int_rx_flag && i_int_rx_en)	
		o_int_rx <= 1;
	else if(i_int_rx_rdy)	
		o_int_rx <= 0;

// 中断标志判断	
always @(posedge i_clk)
	if(i_rst)
		int_rx_flag <= 0;
	else if(i_int_rx_clear)	  // TX2清除中断
		int_rx_flag <= 0;
	else if(o_int_rx)
		int_rx_flag <= 1;

assign	o_fifo_rx_status = {fifo_rx_data_count,fifo_rx_full,fifo_rx_empty};

fifo_uart_8 fifo_uart_rx (
  .clk			(	i_clk					),      // input wire clk
  .srst			(	i_fifo_rx_rst			),    	// input wire srst
  .din			(	user_rx_dout			),      // input wire [7 : 0] din
  .wr_en		(	user_rx_valid			),  	// input wire wr_en
  .rd_en		(	i_fifo_rx_rd			),  	// input wire rd_en
  .dout			(	o_fifo_rx_dout			),    	// output wire [7 : 0] dout
  .full			(	fifo_rx_full			),    	// output wire full
  .empty		(	fifo_rx_empty			),  	// output wire empty
  .data_count	(	fifo_rx_data_count		)  		// output wire [9 : 0] data_count
);


uart_rx #(
	.C_JTTER_WIDTH          (	C_JTTER_WIDTH		)
)uart_rx(
	.i_clk                  (	i_clk      			),             
	.i_rst                	(	i_rst             	),
	.i_uart_rx              (	i_uart_rx           ),
	.i_cfg_en               (	1            		),
	.i_cfg_baud_rate        (	i_cfg_baud_rate     ),
	.i_cfg_parity_en        (	i_cfg_parity_en     ),
	.i_cfg_parity_even      (	i_cfg_parity_even   ),
	.i_cfg_stop_sel         (	i_cfg_stop_sel      ),
	.o_user_rx_valid        (	user_rx_valid     	),
	.o_user_rx_dout         (	user_rx_dout      	),
	.o_user_rx_error        (	user_rx_error     	)
	);


//**************************************************************



//**************************************************************
// tx
//**************************************************************
(* mark_debug = "true" *)reg  					user_tx_start 		;
(* mark_debug = "true" *)wire 		[7:0]		user_tx_din       	;
(* mark_debug = "true" *)wire 					user_tx_busy      	;
(* mark_debug = "true" *)wire 					fifo_tx_pfull      	;
(* mark_debug = "true" *)wire 					fifo_tx_full      	;
(* mark_debug = "true" *)wire 					fifo_tx_empty      	;
(* mark_debug = "true" *)wire 		[10:0]		fifo_tx_data_count	;
(* mark_debug = "true" *)reg  					int_tx_flag	;


// 产生PCIE中断
// 产生中断条件：发送FIFO剩余空间大于设置的门限值并且中断标志为0
always @(posedge i_clk)
	if(i_rst)
		o_int_tx <= 0;
	else if( 1000 >= i_int_tx_threshold[9:0] + fifo_tx_data_count && !int_tx_flag && i_int_tx_en)	
		o_int_tx <= 1;
	else if(i_int_tx_rdy)	
		o_int_tx <= 0;

// 中断标志判断	
always @(posedge i_clk)
	if(i_rst)
		int_tx_flag <= 0;
	else if(i_int_tx_clear)	  // TX2清除中断
		int_tx_flag <= 0;
	else if(o_int_tx)
		int_tx_flag <= 1;




assign o_fifo_tx_status = {fifo_tx_data_count,fifo_tx_pfull,fifo_tx_empty};

fifo_uart_8_FWFT fifo_uart_tx (
  .clk			(	i_clk					),      // input wire clk
  .srst			(	i_fifo_tx_rst			),    	// input wire srst
  .din			(	i_fifo_tx_din			),      // input wire [7 : 0] din
  .wr_en		(	i_fifo_tx_wr			),  	// input wire wr_en
  .rd_en		(	user_tx_start			),  	// input wire rd_en
  .dout			(	user_tx_din				),    	// output wire [7 : 0] dout
  .prog_full	(	fifo_tx_pfull			),    	// output wire prog_full
  .full			(	fifo_tx_full			),    	// output wire full
  .empty		(	fifo_tx_empty			),  	// output wire empty
  .data_count	(	fifo_tx_data_count		)  		// output wire [9 : 0] data_count
);	

always @(posedge i_clk)
	if(i_rst)
		user_tx_start	<=	0;
	else if(!fifo_tx_empty)
		user_tx_start	<=	!user_tx_busy;
		


uart_tx uart_tx(
	.i_clk                  (	i_clk      			),             
	.i_rst                	(	i_rst             	),
	.o_uart_tx              (	o_uart_tx      		),
	.i_cfg_en               (	1            		),
	.i_cfg_baud_rate        (	i_cfg_baud_rate     ),
	.i_cfg_parity_en        (	i_cfg_parity_en     ),
	.i_cfg_parity_even      (	i_cfg_parity_even   ),
	.i_cfg_stop_sel         (	i_cfg_stop_sel      ),
	.i_user_tx_start        (	user_tx_start     	),
	.i_user_tx_din          (	user_tx_din       	),
	.o_user_tx_busy         (	user_tx_busy      	)
	);
//**************************************************************
		
endmodule
