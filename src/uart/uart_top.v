`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2021/03/23 11:22:40
// Design Name: 
// Module Name: uart_top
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


module uart_top(
	input	wire								i_clk				,
	input	wire								i_rst				,
	
	input	wire								i_signal_1Hz		,
	input	wire								i_signal_10M		,
	output	wire								o_signal_1Hz		,
	output	wire								o_signal_10M		,
	output	wire								o_signal_1Hz_ren	,
	output	wire								o_signal_10M_ren	,
	output	wire								o_signal_1Hz_de		,
	output	wire								o_signal_10M_de		,
	output	reg									o_rx_485_flag		,
				
	input	wire								i_uart0_rx			,
	output	wire								o_uart0_tx			,
	
	input	wire								i_uart1_rx			,
	output	wire								o_uart1_tx			,

	input	wire								i_uart2_rx			,
	output	wire								o_uart2_tx			,

   	input	wire	[2:0]						i_user_wr_valid		,	//通过串口发�?�的数据有效�?4’b0001:串口0有效�?4’b0010:串口1有效�?4’b0100:串口2有效�?4’b1000:串口3有效
   	input	wire	[23:0]						i_user_wr_data		,	//通过串口发�?�的数据�?7-0：串�?0�?15-8：串�?1�?23-16：串�?2�?31-24：串�?3

   	input	wire	[2:0]						i_user_rd_en		,	//通过串口接收的数据，4’b0001:串口0�?4’b0010:串口1�?4’b0100:串口2�?4’b1000:串口3
   	output	wire	[23:0]						o_user_rd_data		,   //读取的数�?	
 
   	input	wire								i_cfg0_valid		,	//串口0配置信息有效信号
   	input	wire	[31:0]						i_cfg0_baud_rate	,   //串口0波特�?
   	input	wire	[2:0]						i_cfg0_mode			,   //串口0模式配置
	output	wire	[9:0]						o_user0_rd_count	,	//串口0读取缓存空间中缓存的数据�?
	
   	input	wire								i_cfg1_valid		,	//串口1配置信息有效信号
   	input	wire	[31:0]						i_cfg1_baud_rate	,   //串口1波特�?
   	input	wire	[2:0]						i_cfg1_mode			,   //串口1模式配置
	output	wire	[9:0]						o_user1_rd_count	,	//串口1读取缓存空间中缓存的数据�?
	
   	input	wire								i_cfg2_valid		,	//串口2配置信息有效信号
   	input	wire	[31:0]						i_cfg2_baud_rate	,   //串口2波特�?
   	input	wire	[2:0]						i_cfg2_mode			,   //串口2模式配置
	output	wire	[9:0]						o_user2_rd_count		//串口2读取缓存空间中缓存的数据�?

	);

localparam		param_1s		=	125	 * 1000 * 1000; 

	wire	[7:0]								user0_rd_data		;
	wire	[7:0]								user1_rd_data		;
	wire	[7:0]								user2_rd_data		;
	wire                                       	i_cfg0_rx_len;//add
	
	assign o_user_rd_data = {user2_rd_data,user1_rd_data,user0_rd_data};

//`define		UART_EN

`ifdef		UART_EN

assign	o_signal_1Hz_ren		= 0;
assign	o_signal_10M_ren		= 0;
assign	o_signal_1Hz_de			= 0;
assign	o_signal_10M_de			= 0;

   uart_user uart0_inst(
   	.i_clk										(i_clk					),	// 大于波特率的10倍以�?
   	.i_rst										(i_rst					),	// 同步复位，高有效
														
   	.i_uart_rx									(i_uart0_rx				),	// 连接外部
   	.o_uart_tx									(o_uart0_tx				),	// 连接外部	
	
   	.i_user_wr_valid							(i_user_wr_valid[0]		),	//通过串口发�?�的数据有效�?4’b0001:串口0有效�?4’b0010:串口1有效�?4’b0100:串口2有效�?4’b1000:串口3有效
   	.i_user_wr_data								(i_user_wr_data[7:0]	),	//通过串口发�?�的数据�?7-0：串�?0�?15-8：串�?1�?23-16：串�?2�?31-24：串�?3
	
   	.o_user_rd_data								(user0_rd_data			),  //读取的数�?
   	.i_uart_rd_en								(i_user_rd_en[0]		),  //标志当前串口属于哪一路串口，4’d1：串�?0�?4’d2：串�?1�?4’d3：串�?2�?4’d4：串�?3
   	.o_uart_rd_count							(o_user0_rd_count		),	//读取缓存空间中缓存的数据�?
		
   	.i_cfg_valid								(i_cfg0_valid			),	//配置信息有效信号
   	.i_cfg_baud_rate							(i_cfg0_baud_rate		),  //串口波特�?
   	.i_cfg_mode									(i_cfg0_mode			) //串口模式配置
//   	.i_cfg_rx_len	    						( /*i_cfg0_rx_len	   */ 	)   //串口接收数据帧长�?
   );	
	
	
   uart_user uart1_inst(
   	.i_clk										(i_clk					),	// 大于波特率的10倍以�?
   	.i_rst										(i_rst					),	// 同步复位，高有效
														
   	.i_uart_rx									(i_uart1_rx				),	// 连接外部
   	.o_uart_tx									(o_uart1_tx				),	// 连接外部	
	
   	.i_user_wr_valid							(i_user_wr_valid[1]		),	//通过串口发�?�的数据有效�?4’b0001:串口0有效�?4’b0010:串口1有效�?4’b0100:串口2有效�?4’b1000:串口3有效
   	.i_user_wr_data								(i_user_wr_data[15:8]	),	//通过串口发�?�的数据�?7-0：串�?0�?15-8：串�?1�?23-16：串�?2�?31-24：串�?3
  
   	.o_user_rd_data								(user1_rd_data			),  //读取的数�?
   	.i_uart_rd_en								(i_user_rd_en[1]		),  //标志当前串口属于哪一路串口，4’d1：串�?0�?4’d2：串�?1�?4’d3：串�?2�?4’d4：串�?3
   	.o_uart_rd_count							(o_user1_rd_count		),	//读取缓存空间中缓存的数据�?
		
   	.i_cfg_valid								(i_cfg1_valid			),	//配置信息有效信号
   	.i_cfg_baud_rate							(i_cfg1_baud_rate		),  //串口波特�?
   	.i_cfg_mode									(i_cfg1_mode			)   //串口模式配置
   );	



   uart_user uart2_inst(
   	.i_clk										(i_clk					),	// 大于波特率的10倍以�?
   	.i_rst										(i_rst					),	// 同步复位，高有效
														
   	.i_uart_rx									(i_uart2_rx				),	// 连接外部
   	.o_uart_tx									(o_uart2_tx				),	// 连接外部	
	
   	.i_user_wr_valid							(i_user_wr_valid[2]		),	//通过串口发�?�的数据有效�?4’b0001:串口0有效�?4’b0010:串口1有效�?4’b0100:串口2有效�?4’b1000:串口3有效
   	.i_user_wr_data								(i_user_wr_data[23:16]	),	//通过串口发�?�的数据�?7-0：串�?0�?15-8：串�?1�?23-16：串�?2�?31-24：串�?3
  
   	.o_user_rd_data								(user2_rd_data			),  //读取的数�?
   	.i_uart_rd_en								(i_user_rd_en[2]		),  //标志当前串口属于哪一路串口，4’d1：串�?0�?4’d2：串�?1�?4’d3：串�?2�?4’d4：串�?3
   	.o_uart_rd_count							(o_user2_rd_count		),	//读取缓存空间中缓存的数据�?
		
   	.i_cfg_valid								(i_cfg2_valid			),	//配置信息有效信号
   	.i_cfg_baud_rate							(i_cfg2_baud_rate		),  //串口波特�?
   	.i_cfg_mode									(i_cfg2_mode			)   //串口模式配置
   );

`else

assign	o_signal_1Hz_ren		= signal_1Hz_ren	;
assign	o_signal_10M_ren		= signal_10M_ren	;
assign	o_signal_1Hz_de			= signal_1Hz_de		;
assign	o_signal_10M_de			= signal_10M_de		;

reg	[31:0]	cnt_1s;
reg			tx_vld;
reg	[7:0]	tx_data;

reg			signal_1Hz_ren	;
reg			signal_10M_ren	;
reg			signal_1Hz_de	;
reg			signal_10M_de	;
reg			rx_en;
reg			flag;
reg			rx_err1;
reg			rx_err2;
reg			rx_err3;
reg			rx_err4;
reg			rx_err5;
wire[7:0]	rx_data1;
wire[7:0]	rx_data2;
wire[7:0]	rx_data3;
wire[7:0]	rx_data4;
wire[7:0]	rx_data5;

always @(posedge i_clk)begin
	if(i_rst)
		cnt_1s	<= 0;
	else if(cnt_1s>=param_1s-1)
		cnt_1s	<= 0;
	else 
		cnt_1s	<= cnt_1s + 1;
end

always @(posedge i_clk)begin
	if(i_rst)
		flag	<= 0;
	else if(cnt_1s==param_1s-5)
		flag	<= !flag;
	else 
		flag	<= flag;
end

always @(posedge i_clk)begin
	if(i_rst)
		tx_vld	<= 0;
	else if(cnt_1s==100)
		tx_vld	<= 1;
	else 
		tx_vld	<= 0;
end
always @(posedge i_clk)begin
	if(i_rst)
		tx_data	<= 0;
	else if(cnt_1s==param_1s-10)
		tx_data	<= tx_data + 1;
	else 
		tx_data	<= tx_data;
end
	
always @(posedge i_clk)begin
	if(i_rst)
		rx_en	<= 0;
	else if(cnt_1s==param_1s-20)
		rx_en	<= 1;
	else 
		rx_en	<= 0;
end

always @(posedge i_clk)begin
	if(i_rst)
		rx_err1	<= 0;
	else if(cnt_1s==param_1s-18 && tx_data!=rx_data1)
		rx_err1	<= 1;
	else 
		rx_err1	<= rx_err1;
end		
always @(posedge i_clk)begin
	if(i_rst)
		rx_err2	<= 0;
	else if(cnt_1s==param_1s-18 && tx_data!=rx_data2)
		rx_err2	<= 1;
	else 
		rx_err2	<= rx_err2;
end	
always @(posedge i_clk)begin
	if(i_rst)
		rx_err3	<= 0;
	else if(cnt_1s==param_1s-18 && tx_data!=rx_data3)
		rx_err3	<= 1;
	else 
		rx_err3	<= rx_err3;
end	

always @(posedge i_clk)begin
	if(i_rst)begin
		signal_1Hz_ren	<= 0;
		signal_10M_ren	<= 0;
		signal_1Hz_de	<= 0;
		signal_10M_de	<= 0;
	end
	else if(flag)begin
		signal_1Hz_ren	<= 0;
		signal_10M_ren	<= 1;
		signal_1Hz_de	<= 0;
		signal_10M_de	<= 1;
	end
	else begin
		signal_1Hz_ren	<= 1;
		signal_10M_ren	<= 0;
		signal_1Hz_de	<= 1;
		signal_10M_de	<= 0;
	end
end
			
always @(posedge i_clk)begin
	if(i_rst)
		rx_err5	<= 0;
	else if(cnt_1s==param_1s-18 && tx_data!=rx_data4 && flag)
		rx_err5	<= 1;
	else 
		rx_err5	<= rx_err5;
end	
always @(posedge i_clk)begin
	if(i_rst)
		rx_err4	<= 0;
	else if(cnt_1s==param_1s-18 && tx_data!=rx_data5 && !flag)
		rx_err4	<= 1;
	else 
		rx_err4	<= rx_err4;
end		

   uart_user uart0_inst(
   	.i_clk										(i_clk					),	// 大于波特率的10倍以丿
   	.i_rst										(i_rst					),	// 同步复位，高有效
														
   	.i_uart_rx									(i_uart0_rx				),	// 连接外部
   	.o_uart_tx									(o_uart0_tx				),	// 连接外部	
	
   	.i_user_wr_valid							(tx_vld					),	//通过串口发鿁的数据有效＿4’b0001:串口0有效〿4’b0010:串口1有效〿4’b0100:串口2有效〿4’b1000:串口3有效
   	.i_user_wr_data								(tx_data				),	//通过串口发鿁的数据＿7-0：串叿0〿15-8：串叿1〿23-16：串叿2〿31-24：串叿3
	
   	.o_user_rd_data								(rx_data1				),  //读取的数捿
   	.i_uart_rd_en								(rx_en					),  //标志当前串口属于哪一路串口，4’d1：串叿0〿4’d2：串叿1〿4’d3：串叿2〿4’d4：串叿3
   	.o_uart_rd_count							(),	//读取缓存空间中缓存的数据釿
		
   	.i_cfg_valid								(1						),	//配置信息有效信号
   	.i_cfg_baud_rate							(1085					),  //串口波特玿
   	.i_cfg_mode									(0						) //串口模式配置
   );	
	
   uart_user uart1_inst(
   	.i_clk										(i_clk					),	// 大于波特率的10倍以丿
   	.i_rst										(i_rst					),	// 同步复位，高有效
														
   	.i_uart_rx									(i_uart1_rx				),	// 连接外部
   	.o_uart_tx									(o_uart1_tx				),	// 连接外部	
	
   	.i_user_wr_valid							(tx_vld					),	//通过串口发鿁的数据有效＿4’b0001:串口0有效〿4’b0010:串口1有效〿4’b0100:串口2有效〿4’b1000:串口3有效
   	.i_user_wr_data								(tx_data				),	//通过串口发鿁的数据＿7-0：串叿0〿15-8：串叿1〿23-16：串叿2〿31-24：串叿3
  
   	.o_user_rd_data								(rx_data2				),  //读取的数捿
   	.i_uart_rd_en								(rx_en					),  //标志当前串口属于哪一路串口，4’d1：串叿0〿4’d2：串叿1〿4’d3：串叿2〿4’d4：串叿3
   	.o_uart_rd_count							(),	//读取缓存空间中缓存的数据釿
		
   	.i_cfg_valid								(1						),	//配置信息有效信号
   	.i_cfg_baud_rate							(1085					),  //串口波特玿
   	.i_cfg_mode									(0						)   //串口模式配置
   );	

   uart_user uart2_inst(
   	.i_clk										(i_clk					),	// 大于波特率的10倍以丿
   	.i_rst										(i_rst					),	// 同步复位，高有效
														
   	.i_uart_rx									(i_uart2_rx				),	// 连接外部
   	.o_uart_tx									(o_uart2_tx				),	// 连接外部	
	
   	.i_user_wr_valid							(tx_vld					),	//通过串口发鿁的数据有效＿4’b0001:串口0有效〿4’b0010:串口1有效〿4’b0100:串口2有效〿4’b1000:串口3有效
   	.i_user_wr_data								(tx_data				),	//通过串口发鿁的数据＿7-0：串叿0〿15-8：串叿1〿23-16：串叿2〿31-24：串叿3
  
   	.o_user_rd_data								(rx_data3				),  //读取的数捿
   	.i_uart_rd_en								(rx_en					),  //标志当前串口属于哪一路串口，4’d1：串叿0〿4’d2：串叿1〿4’d3：串叿2〿4’d4：串叿3
   	.o_uart_rd_count							(),	//读取缓存空间中缓存的数据釿
		
   	.i_cfg_valid								(1						),	//配置信息有效信号
   	.i_cfg_baud_rate							(1085					),  //串口波特玿
   	.i_cfg_mode									(0						)   //串口模式配置
   );

   uart_user uart_485_1(
   	.i_clk										(i_clk					),	// 大于波特率的10倍以丿
   	.i_rst										(i_rst					),	// 同步复位，高有效
														
   	.i_uart_rx									(i_signal_1Hz			),	// 连接外部
   	.o_uart_tx									(o_signal_1Hz			),	// 连接外部	
	
   	.i_user_wr_valid							(tx_vld && (!flag)		),	//通过串口发鿁的数据有效＿4’b0001:串口0有效〿4’b0010:串口1有效〿4’b0100:串口2有效〿4’b1000:串口3有效
   	.i_user_wr_data								(tx_data				),	//通过串口发鿁的数据＿7-0：串叿0〿15-8：串叿1〿23-16：串叿2〿31-24：串叿3
  
   	.o_user_rd_data								(rx_data4				),  //读取的数捿
   	.i_uart_rd_en								(rx_en && flag			),  //标志当前串口属于哪一路串口，4’d1：串叿0〿4’d2：串叿1〿4’d3：串叿2〿4’d4：串叿3
   	.o_uart_rd_count							(),	//读取缓存空间中缓存的数据釿
		
   	.i_cfg_valid								(1						),	//配置信息有效信号
   	.i_cfg_baud_rate							(1085					),  //串口波特玿
   	.i_cfg_mode									(0						)   //串口模式配置
   );
   
   uart_user uart_485_2(
   	.i_clk										(i_clk					),	// 大于波特率的10倍以丿
   	.i_rst										(i_rst					),	// 同步复位，高有效
														
   	.i_uart_rx									(i_signal_10M			),	// 连接外部
   	.o_uart_tx									(o_signal_10M			),	// 连接外部	
	
   	.i_user_wr_valid							(tx_vld && flag			),	//通过串口发鿁的数据有效＿4’b0001:串口0有效〿4’b0010:串口1有效〿4’b0100:串口2有效〿4’b1000:串口3有效
   	.i_user_wr_data								(tx_data				),	//通过串口发鿁的数据＿7-0：串叿0〿15-8：串叿1〿23-16：串叿2〿31-24：串叿3
  
   	.o_user_rd_data								(rx_data5				),  //读取的数捿
   	.i_uart_rd_en								(rx_en && (!flag)		),  //标志当前串口属于哪一路串口，4’d1：串叿0〿4’d2：串叿1〿4’d3：串叿2〿4’d4：串叿3
   	.o_uart_rd_count							(),	//读取缓存空间中缓存的数据釿
		
   	.i_cfg_valid								(1						),	//配置信息有效信号
   	.i_cfg_baud_rate							(1085					),  //串口波特玿
   	.i_cfg_mode									(0						)   //串口模式配置
   );

always @(posedge i_clk)begin
	if(i_rst)
		o_rx_485_flag	<= 0;
	else if(rx_err1 || rx_err2 || rx_err3 || rx_err4 || rx_err5)
		o_rx_485_flag	<= 0;
	else 
		o_rx_485_flag	<= 1;
end

`endif

endmodule
