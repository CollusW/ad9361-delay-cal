`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2021/03/23 09:14:26
// Design Name: 
// Module Name: uart_user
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


module uart_user(
	input	wire								i_clk				,	// 大于波特率的10倍以上
	input	wire								i_rst				,	// 同步复位，高有效
								
	input   wire   								i_uart_rx			,	// 连接外部
	output  wire   								o_uart_tx			,	// 连接外部	

	input	wire								i_user_wr_valid		,	//通过串口发送的数据有效，
	input	wire	[7:0]						i_user_wr_data		,	//通过串口发送的数据，

	output	wire	[7:0]						o_user_rd_data		,   //读取的数据
	input	wire								i_uart_rd_en		,   //标志当前串口属于哪一路串口
	output	wire	[10:0]						o_uart_rd_count		,	//读取缓存空间中缓存的数据量
	output	wire	   						    o_uart_rd_empty		,	//读取缓存空间中缓存的数据量
	
	input	wire								i_cfg_valid			,	//配置信息有效信号
	input	wire	[31:0]						i_cfg_baud_rate		,   //串口波特率
	input	wire	[2:0]						i_cfg_mode			    //串口模式配置
	
    );
	
// 配置接口
	reg    [31:0]								cfg_baud_rate		;	// baud rate
	reg            								cfg_parity_en		;	// parity  enable
	reg            								cfg_parity_even		;	// 0 : odd ,   1 :even
	reg            								cfg_stop_sel		;	// 0 : 1bit stop,    1 : 2bit stop


	reg 										fifo_rx_rst			;	//接收驱动复位
    reg 										fifo_tx_rst         ;   //发送驱动复位
	wire 										fifo_rx_rd			;	//接收数据读使能
	wire 	[7:0]								fifo_rx_dout    	;	//接收数据
(*mark_debug="true"*)   wire    [12:0]  							fifo_tx_status    	;	// {fifo_tx_data_count,fifo_tx_pfull,fifo_tx_empty}
(*mark_debug="true"*)	wire    [12:0]  							fifo_rx_status    	;	// {fifo_rx_data_count,fifo_rx_full,fifo_rx_empty}
	
	
//###################配置信息所存############################//
	always @(posedge i_clk) begin
		if(i_rst == 1'd1) begin
			fifo_rx_rst		<= 1'd1		;
		    fifo_tx_rst     <= 1'd1		;
			cfg_baud_rate	<= 32'd0	;	
			cfg_parity_en	<= 1'd0		;	
			cfg_parity_even	<= 1'd0		;	
			cfg_stop_sel	<= 1'd0		;	
		end
		else if(i_cfg_valid == 1'd1) begin			//配置信息有效，将配置信息所存
			fifo_rx_rst		<= 1'd0				;	//配置完毕后，驱动开始接收数据
		    fifo_tx_rst     <= 1'd0				;   //配置完毕后，驱动开始发送数据
			cfg_baud_rate	<= i_cfg_baud_rate	;	
			cfg_parity_en	<= i_cfg_mode[0]	;	
			cfg_parity_even	<= i_cfg_mode[1]	;	
			cfg_stop_sel	<= i_cfg_mode[2]	;
		end
		else begin
			fifo_rx_rst		<= fifo_rx_rst		;
		    fifo_tx_rst     <= fifo_tx_rst		;
			cfg_baud_rate	<= cfg_baud_rate	;	
			cfg_parity_en	<= cfg_parity_en	;	
			cfg_parity_even	<= cfg_parity_even	;	
			cfg_stop_sel	<= cfg_stop_sel		;	
		end
	end 
//###########################################################//	



	assign  o_uart_rd_count =  fifo_rx_status[12:2] ;
	assign  o_uart_rd_empty =  fifo_rx_status[0];
	
	
	
	
		
		

	
   uart_ctrl uart_ctrl_inst(
    .i_clk							(i_clk				),			
    .i_rst							(i_rst				),			
	
    .i_uart_rx						(i_uart_rx			),			
    .o_uart_tx						(o_uart_tx			),			
	
    .i_cfg_baud_rate				(cfg_baud_rate		),			
    .i_cfg_parity_en				(cfg_parity_en		),        	
    .i_cfg_parity_even				(cfg_parity_even	),			
    .i_cfg_stop_sel					(cfg_stop_sel		),         
   	
    .i_int_rx_en					(1'd0				),	
    .i_int_rx_clear					(1'd0				),
    .i_int_rx_threshold				(16'd0				),
    .i_int_tx_rdy					(1'd0				),
    .o_int_tx						(					),
   
    .i_int_tx_en					(1'd0				),	
    .i_int_tx_clear					(1'd0				),
    .i_int_tx_threshold				(16'd0				),
    .i_int_rx_rdy					(1'd0				),
    .o_int_rx						(					),
   
    .i_fifo_rx_rst					(fifo_rx_rst		),
    .i_fifo_tx_rst					(fifo_tx_rst		),
    .i_fifo_rx_rd					(i_uart_rd_en		),
    .o_fifo_rx_dout    				(o_user_rd_data  	),
    .i_fifo_tx_wr      				(i_user_wr_valid	),
    .i_fifo_tx_din     				(i_user_wr_data		),  
    .o_fifo_tx_status    			(fifo_tx_status 	), 
    .o_fifo_rx_status    			(fifo_rx_status 	)	   
   );	
	
	

		
	
	
endmodule
