//--------------------------------------------------
//-- Title : uart_rx
//-- Project : uart_rx
//-- File :
//--------------------------------------------------
//-- Author : fuxiaowei
//--Contact : fxw@stdtech.cn
//-- Created : 2018.12.24
//-- Last updatd : 2019.05.17
//-- Synthesizer :
//-- Simulator :
//-- Target :
//--------------------------------------------------
//-- Description ：
// 可以自定义发送波特率, 波特率参数(i_cfg_baud_rate)=i_clk/波特率，大于16, 并且抗毛刺
//--------------------------------------------------
//-- Copyright(c)2018,stdtech. Revision
//--------------------------------------------------
//-- Date : 2018. 12
//-- Modifier : fuxiaowei
//-- Description : 串口接收模块
// Revision 1.0 - File Created
//--------------------------------------------------
//--------------------------------------------------
//-- Date : 2019. 05
//-- Modifier : fuxiaowei
//-- Description : 串口接收模块
// Revision 1.1 - 起始位判断改为下降沿
//				  串口接收数据错误标识中增加了对于1个停止位的判断
//--------------------------------------------------
//--------------------------------------------------
//-- Date : 2019. 11
//-- Modifier : fuxiaowei
//-- Description : 串口接收模块
// Revision 1.2 - 对接收数据线进行去平滑处理，抗毛刺的能力为C_JTTER_WIDTH除以2再减去2.
//                去掉抗毛刺模块，串口数据直接从中间点获取值 
//				 	  
//--------------------------------------------------
//--------------------------------------------------
//-- Date : 2020. 8
//-- Modifier : fuxiaowei
//-- Description : 串口接收模块
// Revision 1.3 - 修改异步复位为同步复位
//				 	  
//--------------------------------------------------

//--------------------------------------------------
//-- Date : 2020. 10
//-- Modifier : fuxiaowei
//-- Description : 串口接收模块
// Revision 1.4 - 修改平滑处理模块cnt_sum可能出现负值的情况(183#已经出现了)
//				 	  
//--------------------------------------------------

`timescale 1ns/1ps

module uart_rx#(
parameter    C_JTTER_WIDTH   = 16'd20    //去毛刺判决位宽, 建议设置为波特率参数的1/4
)(

input	wire			i_clk,					// 全局时钟
input	wire			i_rst,					// 全局同步复位，高有效

input   wire 			i_uart_rx, 				// 串口接收信号

input   wire            i_cfg_en,				// 配置使能
input   wire   [31:0]   i_cfg_baud_rate, 		// 串口波特率设置
input   wire            i_cfg_parity_en,        // parity  enable
input   wire            i_cfg_parity_even,		// 0 : odd ,   1 :even
input   wire            i_cfg_stop_sel,         // 0 : 1bit stop,    1 : 2bit stop

output   reg            o_user_rx_valid,		// 串口接收数据有效
output   reg   [7:0]    o_user_rx_dout,			// 串口接收数据
output   reg   [1:0]    o_user_rx_error        	// 串口接收数据错误标识， bit0 : parity  ,  bit1 ： stop ，    高有效

);



//***************************************************************************
// wire  and   reg
// 变量定义
//***************************************************************************


reg  	 	[31:0]   	point_2_1;   				// 1/2 cfg_baud_rate
reg  	 	[31:0]   	cfg_baud_rate_lock;         // 锁存波特率
reg            			cfg_stop_sel_lock;          // 锁存停止位选择
reg            			cfg_parity_en_lock;         // 锁存奇偶校验使能
reg            			cfg_parity_even_lock;       // 锁存奇偶校验选择
reg			[31:0] 		cnt_baud;                 	// baud rate count     
reg			[3:0]		cnt_rx;                     // rx bit count
reg         [12:0]      rx_data_buff;               // 接收数据buff
reg         [3:0]       len_data;					// 接收数据长度
reg						rx_done;				  	//  一个字节接收完成标识
reg						rx_start_en;				//  判断到串口帧头
reg						rx_en;				 		//  接收数据使能
reg						i_uart_rx_r0;  
reg						i_uart_rx_r1;

reg						uart_rx_jitter;				// 去抖动后的串口数据
reg						uart_rx_jitter_r0;

					
//***************************************************************************



//***************************************************************************
// 锁存参数  计算波特率 计算接收数据读取位置
//***************************************************************************
//  计算接收数据读取位置
always @(posedge i_clk)begin
	uart_rx_jitter_r0	<=	uart_rx_jitter;
	i_uart_rx_r0		<=	i_uart_rx;
	i_uart_rx_r1		<=	i_uart_rx_r0;
	point_2_1			<=	cfg_baud_rate_lock[31:1];
end	

// 锁存参数
always @(posedge i_clk)
	if(i_rst)begin
		cfg_stop_sel_lock 			<=0;
		cfg_parity_en_lock 			<=0;
		cfg_parity_even_lock		<=0;
	end
	else if(i_cfg_en && !rx_en)begin
		cfg_stop_sel_lock 			<=	i_cfg_stop_sel 		;
		cfg_parity_en_lock 			<=	i_cfg_parity_en 	;
		cfg_parity_even_lock 		<=	i_cfg_parity_even 	;
	end

// 当波特率大于5时锁定波特率
always @(posedge i_clk)
	if(i_rst)
		cfg_baud_rate_lock 			<= 100;
	else if(i_cfg_en && !rx_en && i_cfg_baud_rate > 5)
		cfg_baud_rate_lock 			<=	i_cfg_baud_rate 	;

// baud count	
always @(posedge i_clk)
	if(i_rst)
		cnt_baud <= 0;
	else if(cnt_baud >= cfg_baud_rate_lock-1 || !(rx_en || rx_start_en))	
		cnt_baud <= 0;
	else if(rx_en || rx_start_en)	
		cnt_baud <= cnt_baud + 1;
//***************************************************************************


//***************************************************************************
// 平滑处理 ,对信号进行调理 20191108
//***************************************************************************
reg  [C_JTTER_WIDTH-1:0] 	rxd_shift           	;   //  移位寄存器
reg  [15:0]               	cnt_sum             	;   //  累加值寄存器
reg  [15:0]               	delay_cnt           	;

//对输入的数据进行打两拍处理
//对累加数据进行延时一个毛刺判决位宽
always @(posedge i_clk)
	if(i_rst)
		delay_cnt  <=  16'd0;
	else if(delay_cnt<=C_JTTER_WIDTH)
			delay_cnt   <=  delay_cnt  + 1  ;
	else 
			delay_cnt   <=  delay_cnt       ;
 

///对接收到的数据信息 进行移位处理
always @(posedge i_clk)
	if(i_rst)
		rxd_shift <=  0  ;
	else
		rxd_shift <= {rxd_shift[C_JTTER_WIDTH-2:0],i_uart_rx_r1};
	
///对接收到的数据信息累加 并减去第一个累加数据  实时累加
always @(posedge i_clk)
	if(i_rst)
		cnt_sum <= 16'd0;
	else if (cnt_sum == 0)
		cnt_sum <=  cnt_sum + i_uart_rx_r1;
	else 
		cnt_sum <= cnt_sum + i_uart_rx_r1 - rxd_shift[C_JTTER_WIDTH-1];

	
///对数据信息累加和进行判决  大于等于位宽的1/2 则判为1  否则为0 
always @(posedge i_clk)
	if(i_rst)
		uart_rx_jitter <= 1;
	else if(delay_cnt>=C_JTTER_WIDTH && cnt_sum >=(C_JTTER_WIDTH[7:1]))
		uart_rx_jitter <= 1;
	else if(delay_cnt>=C_JTTER_WIDTH)
		uart_rx_jitter <= 0;
	else
		uart_rx_jitter <= uart_rx_jitter;
		
//***************************************************************************


//***************************************************************************
// 接收数据
//***************************************************************************
// start bit check		
always @(posedge i_clk)
	if(i_rst)
		rx_start_en <= 0;
	//else if(!i_uart_rx_r1 && !rx_en)
	//else if(i_uart_rx_r1 && !i_uart_rx_r0 && !rx_en)	// 20190517 启动判断为下降沿
	else if(uart_rx_jitter_r0 && !uart_rx_jitter && !rx_en)	// 20191108
		rx_start_en <= 1;
	//else if(rx_en)
	else if(rx_en || (rx_start_en && cnt_baud == point_2_1 && uart_rx_jitter == 1)) // 20191203 解决起始位判断错误后 rx_start_en 一直为高的问题。
		rx_start_en <= 0;
	
// receive enable	
always @(posedge i_clk)
	if(i_rst)
		rx_en <= 0;
	else if(rx_start_en && cnt_baud == point_2_1 && uart_rx_jitter == 0)
		rx_en <= 1;
	else if(rx_done)	
		rx_en <= 0;		

// receive bit count	 		
always @(posedge i_clk)
	if(i_rst)
		cnt_rx <= 0;
	else if(rx_en && cnt_baud == point_2_1)
		cnt_rx <= cnt_rx + 1;
	else if(!rx_en)	
		cnt_rx <= 0;	

// receive data buffer		
always @(posedge i_clk)
	if(i_rst)
		rx_data_buff <= 0;
	else if(rx_en && cnt_baud == point_2_1)
		rx_data_buff[cnt_rx] <= uart_rx_jitter;	


// receive data length
always @(posedge i_clk)
	case({cfg_stop_sel_lock,cfg_parity_en_lock})
		{1'b0,1'b0} : len_data <= 8;
		{1'b1,1'b0} : len_data <= 9;
		{1'b0,1'b1} : len_data <= 9;
		{1'b1,1'b1} : len_data <= 10;
		default     : len_data <= 8;
	endcase	
		
// a byte receive done		
always @(posedge i_clk)
	if(i_rst)
		rx_done <= 0;
	else if(rx_en && cnt_baud == point_2_1 && cnt_rx == len_data)
		rx_done <= 1;
	else
		rx_done <= 0;	
//***************************************************************************



//***************************************************************************
// output data		
//***************************************************************************		
always @(posedge i_clk)
	if(i_rst)
		o_user_rx_valid <= 0;
	else if(rx_done)
		o_user_rx_valid <= 1;
	else
		o_user_rx_valid <= 0;
		
always @(posedge i_clk)
	if(i_rst)
		o_user_rx_dout <= 0;
	else if(rx_done)
		o_user_rx_dout <= rx_data_buff[7:0];

// 判断奇偶校验位错误
always @(posedge i_clk)
	if(i_rst)
		o_user_rx_error[0] <= 0;
	else if(rx_done && cfg_parity_en_lock && ((^rx_data_buff[7:0]^(!cfg_parity_even_lock)) != rx_data_buff[8]))
		o_user_rx_error[0] <= 1;
	else if(rx_done && !cfg_parity_en_lock)	
		o_user_rx_error[0] <= 0;

// 判断停止位错误
always @(posedge i_clk)
	if(i_rst)
		o_user_rx_error[1] <= 0;
	else if(rx_done && cfg_stop_sel_lock && cfg_parity_en_lock  && (rx_data_buff[10:9] != 2'b11))
		o_user_rx_error[1] <= 1;
	else if(rx_done && cfg_stop_sel_lock && !cfg_parity_en_lock && (rx_data_buff[9:8] != 2'b11))
		o_user_rx_error[1] <= 1;
	else if(rx_done && !cfg_stop_sel_lock && cfg_parity_en_lock  && (rx_data_buff[9] != 1'b1))	// 20190517 增加对1个停止位的判断
		o_user_rx_error[1] <= 1;
	else if(rx_done && !cfg_stop_sel_lock && !cfg_parity_en_lock && (rx_data_buff[8] != 1'b1))	// 20190517 增加对1个停止位的判断
		o_user_rx_error[1] <= 1;
	else if (rx_done && !cfg_stop_sel_lock)	
		o_user_rx_error[1] <= 0;
		
//***************************************************************************

endmodule