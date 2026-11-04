//--------------------------------------------------
//-- Title : uart_tx
//-- Project : uart_tx
//-- File :
//--------------------------------------------------
//-- Author : fuxiaowei
//--Contact : fxw@stdtech.cn
//-- Created : 2018.12.24
//-- Last updatd : 2018.12.24
//-- Synthesizer :
//-- Simulator :
//-- Target :
//--------------------------------------------------
//-- Description ：
// 可以自定义发送波特率, 波特率参数(i_cfg_baud_rate)=i_clk/波特率，大于16
//--------------------------------------------------
//-- Copyright(c)2018,stdtech.
//--------------------------------------------------
//-- Date : 2018. 12
//-- Modifier : fuxiaowei
//-- Description : 串口发送模块
//-- v1.1
//--------------------------------------------------
//--------------------------------------------------
//-- Date : 2019. 12
//-- Modifier : fuxiaowei
//-- Description : 串口发送模块
//-- v1.2 优化busy信号，start信号产生示例如下：
//		always @(posedge i_clk)
//			if(i_rst)
//				i_user_tx_start	<=	0;
//			else 
//				i_user_tx_start	<=	!o_user_tx_busy;
//--------------------------------------------------
//--------------------------------------------------
//-- Date : 2020. 08
//-- Modifier : fuxiaowei
//-- Description : 串口发送模块
//-- v1.3 
//--     1: 修改异步复位为同步复位
//--     2: 修改发送数据长度自适用(根据奇偶校验，停止位)，保证发送效率100%
//--------------------------------------------------
`timescale 1ns/1ps

module uart_tx(

input	wire			i_clk,					// 全局时钟
input	wire			i_rst,              	// 全局同步复位，高有效 

output  reg 			o_uart_tx,				// 串口发送信号

input   wire            i_cfg_en,				// 配置使能
input   wire   [31:0]   i_cfg_baud_rate,        // 串口波特率设置
input   wire            i_cfg_parity_en,        // parity  enable
input   wire            i_cfg_parity_even,		// 0 : odd ,   1 :even
input   wire            i_cfg_stop_sel,         // 0 : 1bit stop,    1 : 2bit stop

input   wire            i_user_tx_start,		// 串口发送数据开始
input   wire   [7:0]    i_user_tx_din,  		// 串口发送数据
output  wire            o_user_tx_busy  		// 串口发送数据状态， 高有效

);



//***************************************************************************
// send data
//***************************************************************************

(* mark_debug = "true" *)reg  	 	[31:0]   	cfg_baud_rate_lock;   		// 锁存波特率
(* mark_debug = "true" *)reg            			cfg_parity_en_lock;   		// 锁存奇偶校验使能
(* mark_debug = "true" *)reg            			cfg_parity_even_lock; 		// 锁存奇偶校验选择
(* mark_debug = "true" *)reg            			cfg_stop_sel_lock; 			// 锁存停止位使能
(* mark_debug = "true" *)reg         [7:0]   	user_tx_din_lock;     		// 锁存发送数据
(* mark_debug = "true" *)reg			[31:0] 		cnt_baud;                 	// baud rate count
(* mark_debug = "true" *)reg						baud_tick;        			// 波特率节拍
(* mark_debug = "true" *)reg			[3:0]		cnt;                      	// tx bit count
(* mark_debug = "true" *)reg         [12:0]      data_temp;					// 发送数据缓冲
(* mark_debug = "true" *)reg						parity_val;				  	// 奇偶校验位计算结果
(* mark_debug = "true" *)reg						user_tx_start_r0;			// 对user_tx_start信号打一拍
(* mark_debug = "true" *)reg 					user_tx_busy_temp;			// BUSY
(* mark_debug = "true" *)reg 		[3:0]		tx_len;						// 发送的数据长度

always @(posedge i_clk)begin
	user_tx_start_r0	<=	i_user_tx_start     ;
	user_tx_din_lock 	<=	i_user_tx_din 		;	
end

// 计算发送数据长度
always @(posedge i_clk)
	if(i_rst)
		tx_len <= 9;
	else if(cfg_parity_en_lock && cfg_stop_sel_lock)	
		tx_len <= 11;
	else if(cfg_parity_en_lock)	
		tx_len <= 10;
	else	
		tx_len <= 9;
		
// 锁存串口参数	
always @(posedge i_clk)
	if(i_rst)begin
		cfg_parity_en_lock 			<=0;
		cfg_parity_even_lock 		<=0;
	end
	else if(i_cfg_en && !o_user_tx_busy)begin
		cfg_parity_en_lock 			<=	i_cfg_parity_en 	;
		cfg_parity_even_lock 		<=	i_cfg_parity_even 	;
		cfg_stop_sel_lock 			<=	i_cfg_stop_sel 	;
	end	

// 当波特率大于5时锁定波特率
always @(posedge i_clk)
	if(i_rst)
		cfg_baud_rate_lock 			<= 100;
	else if(i_cfg_en && !o_user_tx_busy && i_cfg_baud_rate > 5)
		cfg_baud_rate_lock 			<=	i_cfg_baud_rate 	;
		
// even or odd parity count
always @(posedge i_clk)
	if(i_rst)	
		parity_val <= 0;
	else if(i_user_tx_start)	
		parity_val <= (^i_user_tx_din)  ^ (!cfg_parity_even_lock);

// compose send data 		
always @(posedge i_clk)
	if(i_rst)
		data_temp <= 0;
	else if(user_tx_start_r0 && cfg_parity_en_lock)begin
		data_temp[12:10] 	<= 3'b111;	
		data_temp[9] 		<= parity_val;
		data_temp[8:1] 		<= user_tx_din_lock;
		data_temp[0] 		<= 1'b0;
	end	
	else if(user_tx_start_r0)begin
		data_temp[12:9] 	<= 4'b1111;	
		data_temp[8:1] 		<= user_tx_din_lock;
		data_temp[0] 		<= 1'b0;
	end
	else
		data_temp			<= data_temp;

// count of baud rate		
always @(posedge i_clk)
	if(i_rst)	
		cnt_baud <= 0;
	else if(cnt_baud >= cfg_baud_rate_lock-1 || !user_tx_busy_temp)	
		cnt_baud <= 0;
	else	
		cnt_baud <= cnt_baud + 1;

always @(posedge i_clk)
	if(i_rst)	
		baud_tick <= 0;
	else if(cnt_baud == cfg_baud_rate_lock-1)	
		baud_tick <= 1;
	else	
		baud_tick <= 0;		

// tx busy		
always @(posedge i_clk)
	if(i_rst)	
		user_tx_busy_temp <= 0;
	else if(cnt >= tx_len && baud_tick)
		user_tx_busy_temp <= 0;
	else if(i_user_tx_start)	
		user_tx_busy_temp <= 1;

assign o_user_tx_busy = user_tx_busy_temp || i_user_tx_start;

// tx count
always @(posedge i_clk)
	if(i_rst)	
		cnt <= 0;
	else if(user_tx_busy_temp && baud_tick)	
		cnt <= cnt + 1;
	else if(!user_tx_busy_temp)	
		cnt <= 0;

// uart_tx
always @(posedge i_clk)
	if(i_rst)	
		o_uart_tx <= 1;
	else if(user_tx_busy_temp && baud_tick)	
		o_uart_tx <= data_temp[cnt];
	else if(!user_tx_busy_temp)	
		o_uart_tx <= 1;	
//***************************************************************************

endmodule