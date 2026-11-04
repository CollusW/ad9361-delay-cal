`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2023/08/04 09:33:32
// Design Name: 
// Module Name: AD9361_CFG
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
//SPIRead	247	// Check RX RF PLL lock status (0x247[1]==1 is locked)
//SPIRead	287	// Check TX RF PLL lock status (0x287[1]==1 is locked)

//`define      resp_test
module AD9361_CFG
    (
        // CLK OSC
        
        input                                    FPGA_SYSTEM_CLOCK                    ,
		
	    output                                   FPGA_422_TX                          ,     //D7
        input                                    FPGA_422_RX                          ,     //E7			
		
																					     
   (*mark_debug="true"*)        output   reg     SW_CTRL                              ,     //V16
        output                                   SW_EN                                ,     //V14    				                           					               
   (*mark_debug="true"*)        output   reg     TR_TX_en                             ,     //A6    active low
   (*mark_debug="true"*)        output   reg     TR_SW_tx_en                          ,     //p18   active low
   (*mark_debug="true"*)        output   reg     TR_SW_rx_en                          ,     //A6    active low
   (*mark_debug="true"*)        output           ANT_SW                               ,     //D8 0切天线0,1切天线1，默认0  

 //  (*mark_debug="true"*)        output  reg                              RF_EN                                ,     //C60低功耗，1正常工作，默认1   
    				                           					               
//        output                                   FPGA_PZ_SPI_SEN                      ,     //A5
//        output                                   FPGA_PZ_SPI_CLK                      ,     //F4
//        output                                   FPGA_PZ_SPI_SDI                      ,     //C5
//        input                                    FPGA_PZ_SPI_LD                       ,     //B6				                           					               	    				                           					               
//        output                                   R_FPGA_TEST_0                        ,     //N17
        
        // AD9361 X Band
        
        input                                    AD9361_X_DATA_CLK_P            ,
        input                                    AD9361_X_DATA_CLK_N            ,
        output                                   AD9361_X_FB_CLK_P              ,
        output                                   AD9361_X_FB_CLK_N              ,
        input                                    AD9361_X_RX_FRAME_P            ,
        input                                    AD9361_X_RX_FRAME_N            ,
        output                                   AD9361_X_TX_FRAME_P            ,
        output                                   AD9361_X_TX_FRAME_N            ,
        output                                   AD9361_X_TXNRX                 ,
        output                                   AD9361_X_ENABLE                ,
        output                                   AD9361_X_RESET                 ,
        output                [5   : 0]          AD9361_X_P0_D_P                ,
        output                [5   : 0]          AD9361_X_P0_D_N                ,
        input                 [5   : 0]          AD9361_X_P1_D_P                ,
        input                 [5   : 0]          AD9361_X_P1_D_N                ,
        output                                   AD9361_X_SPI_CSN               ,
        output                                   AD9361_X_SPI_SCLK              ,
        output                                   AD9361_X_SPI_SDIN              ,
        input                                    AD9361_X_SPI_SDOUT             ,
        input                 [7   : 0]          AD9361_X_CTRL_OUT              ,
        output                [3   : 0]          AD9361_X_CTRL_IN               
    );

      reg                                    RF_EN                               ;
      wire                                   FPGA_PZ_SPI_SEN                     ;    //A5          // output 
      wire                                   FPGA_PZ_SPI_CLK                     ;    //F4          // output 
      wire                                   FPGA_PZ_SPI_SDI                     ;    //C5          // output 
      wire                                   FPGA_PZ_SPI_LD =1'b0                ;    //B6		    // input  
      wire                                   R_FPGA_TEST_0                       ;    //N17         // output 



/***********************************************************************************************************************
*
*                                    Clock Generate
*
***********************************************************************************************************************/
    
    wire                                clk_cfg                                 ;
    wire                                clk_100m                                ;
    wire                                rst_cfg                                 ;
    
    wire                                c_clk_smp                               ;
    wire                                c_rst_smp                               ;

    wire                                c_clk_sys                               ;
    wire                                c_rst_sys                               ;
    
    wire                                x_clk_smp                               ;
    wire                                x_rst_smp                               ;
    
    wire                                x_clk_sys                               ;
    wire                                x_rst_sys                               ;
	
    wire                                o_x_clk_100M                            ;
    wire                                o_x_rst_100M                            ;		
	wire                  				i_adpdclk_LCK            				;  //ad接随路时钟锁定状态
    ClockGen ClockGen
    (
        .i_clk_osc                      ( FPGA_SYSTEM_CLOCK                     ),    // osc clk 40MHz
        
        .o_clk_cfg                      ( clk_cfg                               ),    // config clk 40MHz
        .o_clk_100m                     ( clk_100m                              ),    // config clk 40MHz
        .o_rst_cfg                      ( rst_cfg                               ),
        
        .i_x_clk_data_p                 ( AD9361_X_DATA_CLK_P                   ),    // x ad9361 data clk 160MHz
        .i_x_clk_data_n                 ( AD9361_X_DATA_CLK_N                   ),
           
        .o_adpdclk_LCK                  ( i_adpdclk_LCK                         ),    // x sample clk 40MHz
        .o_x_clk_smp                    ( x_clk_smp                             ),    // x sample clk 40MHz
        .o_x_rst_smp                    ( x_rst_smp                             ),
 
        .o_x_clk_sys                    ( x_clk_sys                             ),    // x system clk 160MHz
        .o_x_rst_sys                    ( x_rst_sys                             ),
		
        .o_x_clk_100M                   ( o_x_clk_100M                          ),    // x system clk 160MHz
        .o_x_rst_100M                   ( o_x_rst_100M                          )				
    );
	// wire     vio_ctrl;
	// wire     vio_TR_SW_tx;
	// wire     vio_TR_SW_rx;	
// assign       TR_SW_tx_en = vio_ctrl? ~TR_SW_tx :TR_SW_tx ;  	
// assign	     TR_SW_rx_en = vio_ctrl? ~TR_SW_rx :TR_SW_rx ;
    // vio_2 vio_2                                    
	// (                                                      
    // .clk                            (  o_x_clk_100M        ),
    // .probe_out0                     (  vio_ctrl            ),
    // .probe_out1                     (  vio_TR_SW_tx        ),
    // .probe_out2                     (  vio_TR_SW_rx        )	

    // );
//assign         TR_SW_tx_en = ~TR_SW_tx ;  	
//assign	     TR_SW_rx_en = ~TR_SW_rx ;
  reg                              TR_SW_tx     ;     //p18   active low
  reg                              TR_SW_rx     ;     //A6    active low

/***********************************************************************************************************************
*
*                                          X AD9361
*
***********************************************************************************************************************/

    (*mark_debug="true"*) wire[11:0]   s_adc_i ;
    (*mark_debug="true"*) wire[11:0]   s_adc_q ;
    (*mark_debug="true"*) wire[11:0]   s_dac_i ;
    (*mark_debug="true"*) wire[11:0]   s_dac_q ;
    (*mark_debug="true"*) reg          i_tx_en ;
    (*mark_debug="true"*) reg          i_rx_en ;
    wire  [7 :0]          o_SRC                 ;//AD9361的AGC控制
	wire                  o_SRC_en              ;		
	wire                  i_zj_en               ;//zj回复使能	 
	wire                  o_zj_en               ;//自检请求包使能	
	wire                  i_adrx_LCK            ;//ad发送本振时钟锁定状态
	wire                  i_adtx_LCK            ;//ad接收本振射频板时钟锁定状态	
	wire                  o_cfg_done;
	
  
    (*mark_debug="true"*)	wire[11:0]       i_ftw_word  ;
    (*mark_debug="true"*)	wire             i_ftw_en    ; 
    (*mark_debug="true"*)   reg [15:0]       s_ftw       ;
    (*mark_debug="true"*)   reg              s_ftw_en    ; 	
	
    AD9361ProXBand AD9361ProXBand
    (
        .i_clk_cfg                      ( clk_cfg                               ),
        .i_rst_cfg                      ( rst_cfg                               ),
        
        .i_clk_data                     ( x_clk_sys                             ),
        .i_rst_data                     ( x_rst_sys                             ),
        
        .i_clk_smp                      ( x_clk_smp                             ),
        .i_rst_smp                      ( x_rst_smp                             ),
        

        .o_ad9361_rstn                  ( AD9361_X_RESET                        ),
                                                 
        .o_tx_ch_en                     ( AD9361_X_TXNRX                        ),
        .o_rx_ch_en                     ( AD9361_X_ENABLE                       ),
                                                 
        .o_fb_clk_p                     ( AD9361_X_FB_CLK_P                     ),
        .o_fb_clk_n                     ( AD9361_X_FB_CLK_N                     ),
                                                 
        .i_rx_frame_p                   ( AD9361_X_RX_FRAME_P                   ),
        .i_rx_frame_n                   ( AD9361_X_RX_FRAME_N                   ),
                                                 
        .o_tx_frame_p                   ( AD9361_X_TX_FRAME_P                   ),
        .o_tx_frame_n                   ( AD9361_X_TX_FRAME_N                   ),
                                                 
        .i_rx_din_p                     ( AD9361_X_P1_D_P                       ),
        .i_rx_din_n                     ( AD9361_X_P1_D_N                       ),
                                                 
        .o_tx_dout_p                    ( AD9361_X_P0_D_P                       ),
        .o_tx_dout_n                    ( AD9361_X_P0_D_N                       ),
                                                 
        .o_spi_csn                      ( AD9361_X_SPI_CSN                      ),
        .o_spi_sclk                     ( AD9361_X_SPI_SCLK                     ),
        .o_spi_sdin                     ( AD9361_X_SPI_SDIN                     ),
        .i_spi_sdout                    ( AD9361_X_SPI_SDOUT                    ),
                                                 
        .i_ctrl_out                     ( AD9361_X_CTRL_OUT                     ),
        .o_ctrl_in                      ( AD9361_X_CTRL_IN                      ),
        
        .o_adc_i                        ( s_adc_i                               ),
        .o_adc_q                        ( s_adc_q                               ),
        
        .i_dac_i                        ( s_dac_i                               ),
        .i_dac_q                        ( s_dac_q                               ),
        
        .o_cfg_done                     ( o_cfg_done                            ),
		
        .i_ftw_word                     ( i_ftw_word                            ),
        .i_ftw_en                       ( i_ftw_en                              ),		
		
        
        .i_tx_en                        ( i_tx_en                               ),    // ( slot_txnrx                            ),
        .i_rx_en                        ( i_rx_en                               ),    // ( slot_enable                           ),
        //////////////////////模式控制
		.i_src_en                       ( o_SRC_en                              ),
        .i_src                          ( o_SRC                                 ),
        //////////////////////zi回复信息
        .i_zj_en                        ( o_zj_en                               ),
        .i_zj_clk                       ( o_x_clk_100M                          ),
        .o_txrxlck_vld                  ( i_zj_en                               ),
        .o_txrxlck                      ( {i_adrx_LCK,i_adtx_LCK}               )
	    
    );
	
/***********************************************************************************************************************
*
*                                        PHY
*
***********************************************************************************************************************/
   (*mark_debug="true"*)   wire  [1:0]                        o_status           ;
   wire                               o_preamble_valid   ;
   wire  [31:0]                       o_preambe_value    ;
   wire  [5:0]                        o_agc_ctrl         ;
   wire                               o_agc_enable       ;
   wire  [7:0]                        o_rssi             ;
   wire  [15:0]                       phy_adc_i          ;
   wire  [15:0]                       phy_adc_q          ;
   wire  [15:0]                       phy_dac_i          ;
   wire  [15:0]                       phy_dac_q          ;
   (*mark_debug="true"*)wire          phy_adc_start      ;
   (*mark_debug="true"*)wire          phy_dac_end        ;
    (*mark_debug="true"*)reg          slot_txnrx         ;
    (*mark_debug="true"*)reg          slot_enable        ;  
    wire                              s_slot_txnrx       ;
    wire                              s_slot_enable      ;  
   ///////////考虑AD泄露的问题/////////////////////////////////
   assign    phy_adc_i              = slot_enable?{{4{s_adc_i[11]}},s_adc_i}:1'b0;
   assign    phy_adc_q              = slot_enable?{{4{s_adc_q[11]}},s_adc_q}:1'b0;
   					             
   assign    s_dac_i                = slot_txnrx ? phy_dac_i [11:0]: 1'b0;
   assign    s_dac_q                = slot_txnrx ? phy_dac_q [11:0]: 1'b0;


	
// );
   (*mark_debug="true"*)    wire                             ad_valid                ;
   (*mark_debug="true"*)    wire   [7:0]                     ad_data                 ;
   (*mark_debug="true"*)    wire                             o_ywdata_valid          ;
   (*mark_debug="true"*)    wire   [7:0]                     o_ywdata                ;   

   (*mark_debug="true"*)    wire 		                     o_pass_end       		 ;	//透传包读取结束
DataLinkPhy_Top DataLinkPhy_Top_inst
(
     .user_rst                      (   o_x_rst_100M      ),  //input         
     .Ad_rst                        (   x_rst_smp         ),  //input         
     .Ad9361_pd_clk                 (   x_clk_smp         ),  //input         
     .o_dac_i                       (   phy_dac_i         ),  //output [15:0] 
     .o_dac_q                       (   phy_dac_q         ),  //output [15:0] 
     .i_adc_i                       (   phy_adc_i         ),  //input  [15:0] 
     .i_adc_q                       (   phy_adc_q         ),  //input  [15:0] 
     												     
     .i_user_clk                    (   o_x_clk_100M      ),  //input         
     .i_tx_en                       (   o_ywdata_valid    ),  //input         
     .i_tx_data                     (   o_ywdata          ),  //input  [7:0]  
     .o_rx_en                       (   ad_valid          ),  //output        
     .o_rx_data                     (   ad_data           ),  //output [7:0]  
     .o_rx_start                    (   phy_adc_start     ),  //output             //找到前导头峰值  3个字节一个start信号，不能作为66帧帧头的起始位置
     .i_tx_start                    (   o_pass_end        ),  //input         
     .o_tx_end                      (   phy_dac_end       ),  //output      
	 
     .i_scramble                    (24'b000010101110110001111100   ),	   
       
     .o_status                      (   o_status          ),  //output [1:0]  
     .o_preamble_valid              (   o_preamble_valid  ),  //output        
     .o_preambe_value               (   o_preambe_value   ),  //output [31:0] 
     .o_agc_ctrl                    (   o_agc_ctrl        ),  //output [5:0]  
     .o_agc_enable                  (   o_agc_enable      ),  //output        
     .o_rssi                        (   o_rssi            )   //output [7:0]  
  );
/***********************************************************************************************************************
*
*                                         时间戳产生
*
***********************************************************************************************************************/
reg [31:0] time_cnt;

always@(posedge o_x_clk_100M)begin 
    if(o_x_rst_100M)begin 
	    time_cnt       <= 32'd0;    
	end
	else begin
	    time_cnt       <= time_cnt+1'b1;    	
	end   
end  
/***********************************************************************************************************************
*
*                                        frame_top
*
***********************************************************************************************************************/


   (*mark_debug="true"*)    wire 		                     o_pass_start     		 ;	//透传包读取开始

    wire				             o_slot_txen      	     ;	//一帧正确接收完成	
   (*mark_debug="true"*)    wire				             resp_pass_done   	     ;	//一帧正确接收完成	
   (*mark_debug="true"*)    wire				             s_dac_rdy   	     ;	//一帧正确接收完成	
   	wire   [31:0]         o_DANID               ;//输出DAN的ID地址码
	wire                  o_DANID_en            ;//输出DAN的ID地址码使能
	wire   [15:0]         o_FTW                 ;//输出频点号
	wire                  o_FTW_en              ;
	wire   [7:0]          o_TR_SEL              ;//天线控制
	wire                  o_TR_SEL_en           ;
	wire  [7 :0]          o_Mode                ;//工作模式选择
	wire                  o_Mode_en             ;	
	//AGC和MAGC情况下的区别

	wire  [7 :0]          o_AGC                 ;//AD9361的AGC控制
	wire                  o_AGC_en              ;	
	wire  [7 :0]          o_ATT                 ;//AD9361输出的信号衰减
	wire                  o_ATT_en              ;
	wire  [7 :0]          o_uart_loop           ;//422串口回环测试
	wire                  o_uart_loop_en        ;		
	wire  [7 :0]          o_rsv                 ;//预留参数查询命令
	wire                  o_rsv_en              ;		

	wire  [31:0]          i_DANID_resp          ;
	wire  [15:0]          i_ftw_resp            ;
	wire  [7 :0]          i_TR_SEL_resp         ;
	wire  [7 :0]          i_mode_resp           ;
	wire  [7 :0]          i_agc_resp            ;
	wire  [7 :0]          i_adsrc_resp          ;
	wire  [7 :0]          i_att_resp            ;
	wire  [7 :0]          i_loop_resp           ;
	wire  [15 :0]         i_rsv_resp            ;
    assign 		i_rsv_resp=16'hC107;			   //版本

   (*mark_debug="true"*)	wire                  i_RF_LCK              ;  //射频板时钟锁定状态

    //assign    i_RF_LCK = FPGA_PZ_SPI_LD;
    assign    i_RF_LCK = o_cfg_done;
    assign   i_ftw_word   =  	{4'd0,s_ftw[15:8]};
    assign   i_ftw_en     =     s_ftw_en;	
		

frame_top frame_top_inst(          
	.i_clk			     	        (  o_x_clk_100M        ),	 //  100MHz
	.i_rst					        (  o_x_rst_100M        ),    //
	///////rx tx 422                                       
    .i_uart_rx					    (  FPGA_422_RX	       ),	 // 连接外部
    .o_uart_tx					    (  FPGA_422_TX	       ),	 // 连接外部	
	//422 tx pass data to AD                               
	.i_slot_tx_rdy                  (  s_dac_rdy           ),    //时隙发送准备好信号
    .o_ywdata_valid                 (  o_ywdata_valid      ),
	.o_ywdata                       (  o_ywdata            ),
    .o_pass_start     		        (  o_pass_start        ),	//透传包读取开始
    .o_pass_end       		        (  o_pass_end          ),	//透传包读取结束
														   
	//ouput parameter control 
	.o_zj_en                        (  o_zj_en             ),
	.o_DANID                        (  o_DANID             ),//输出DAN的ID地址码
	.o_DANID_en                     (  o_DANID_en          ),//输出DAN的ID地址码使能
	.o_FTW                          (  o_FTW               ),//输出频点号
	.o_FTW_en                       (  o_FTW_en            ),
	.o_TR_SEL                       (  o_TR_SEL            ),//天线控制
	.o_TR_SEL_en                    (  o_TR_SEL_en         ),
	.o_Mode                         (  o_Mode              ),//工作模式选择
	.o_Mode_en                      (  o_Mode_en           ),	
	//AGC和MAGC情况下的区别
	.o_AGC                          (  o_AGC               ),//AD9361的AGC控制
	.o_AGC_en                       (  o_AGC_en            ),	
    .o_SRC                          (  o_SRC               ),//
	.o_SRC_en                       (  o_SRC_en            ),	
	.o_ATT                          (  o_ATT               ),//AD9361输出的信号衰减
	.o_ATT_en                       (  o_ATT_en            ),
	.o_uart_loop                    (  o_uart_loop         ),//422串口回环测试
	.o_uart_loop_en                 (  o_uart_loop_en      ),		
	.o_rsv                          (  o_rsv               ),//预留参数查询命令
	.o_rsv_en                       (  o_rsv_en            ),		

	//////////////////////////////////////////////////////
    //rx  AD data to 422                                       
	.i_ad_valid				        (  ad_valid            ),	//
	.i_ad_data				        (  ad_data             ),	//
	.o_resp_done    			    (  resp_pass_done      ),	//
    ///////////////////////////////////////////////////	  
	//input parater to pc	
	//ouput parameter control 
	.i_DANID_resp                   (  o_DANID             ),//( i_DANID_resp         ),
	.i_ftw_resp                     (  o_FTW               ),
	.i_TR_SEL_resp                  (  o_TR_SEL            ),//( i_TR_SEL_resp        ),
	.i_mode_resp                    (  o_Mode              ),//( i_mode_resp          ),
	.i_agc_resp                     (  i_agc_resp          ),
	.i_adsrc_resp                   (  o_SRC               ),//( i_adsrc_resp         ),
	.i_att_resp                     (  i_att_resp          ),
	.i_loop_resp                    (  i_loop_resp         ),
	.i_rsv_resp                     (  i_rsv_resp          ),
										 				
	.i_zj_en                        (  i_zj_en             ),  //zj回复使能
	.i_RF_LCK                       (  i_RF_LCK            ),  //射频板时钟锁定状态
	.i_adrx_LCK                     (  i_adrx_LCK          ),  //ad发送本振时钟锁定状态
	.i_adtx_LCK                     (  i_adtx_LCK          ),  //ad接收本振射频板时钟锁定状态
	.i_adpdclk_LCK                  (  i_adpdclk_LCK       ),   //ad接随路时钟锁定状态
	 /////////////////////////////////////////////////////												   
    .time_cnt                       (  time_cnt            )   //时间戳
   // .i_slot_txen                    (  o_slot_txen        )    //主设备发送帧使能,来自slot模块 
    );
/***********************************************************************************************************************
*
*                                          ant_sw
*
***********************************************************************************************************************/	
   wire                              s_TR_SW_tx     ;    //p18   active low
ant_sw_design ant_sw_design(
	.i_clk			     	(o_x_clk_100M   ),	//  100MHz
	.i_rst					(o_x_rst_100M   ), //
	
	.i_txnrx                (s_slot_txnrx   ),
	.s_TR_SW_tx             (s_TR_SW_tx     ),
	.resp_pass_done         (resp_pass_done ),

	.i_TR_SEL               (o_TR_SEL       ),
	.i_TR_SEL_en            (o_TR_SEL_en    ),
	.o_ant_sw               (ANT_SW         )
	
    );	
	
/***********************************************************************************************************************
*
*                                        time_slot
*
***********************************************************************************************************************/
    wire                             ms_slot_start         ;     //1: 电平有效，产生主设备的时序控制，只有在主设备的时候需要控为1，同时将改模块的主存参数进行修改
    wire                             slot_tx_rdy           ;
    wire                             s_sw_ctrl             ;
    wire                             uart_src_test         ;
    wire                             vio_rf_ctrl_en        ;
    wire                             vio_ftw_en            ;
    reg                              vio_ftw_en_r          ;
    wire[15:0]                       vio_ftw               ;
    (*mark_debug="true"*)reg [7:0]                        s_mode                ;	
    (*mark_debug="true"*)wire                             vio_mode_en           ;
    (*mark_debug="true"*)reg                              vio_mode_en_r         ;
    (*mark_debug="true"*)wire[7:0]                        vio_mode              ;
	(*mark_debug="true"*)wire                             vio_cnt_rst;
    vio_RF_rx vio_RF_rx                                    
	(                                                      
    .clk                            (  o_x_clk_100M        ),
    .probe_out0                     (  uart_src_test       ),
    .probe_out1                     (  vio_rf_ctrl_en      ),
    .probe_out2                     (  vio_ftw_en          ),
    .probe_out3                     (  vio_ftw             ),
    .probe_out4                     (  vio_mode_en         ),
    .probe_out5                     (  vio_mode            ),
    .probe_out6                     (  vio_cnt_rst         )
    );

  // assign    ANT_SW              = o_TR_SEL[0]   ;     //0切天线0,   1切天线1，默认0
  assign    SW_EN               = 1'b1          ;     //恒位1

always@(posedge o_x_clk_100M)
    begin 
        if(o_x_rst_100M)begin 
	        s_mode       <= 8'h00;    //正常工作，时隙控制
	    end else if(~vio_mode_en_r&vio_mode_en)begin
	        s_mode       <= vio_mode;  //8'd2;    //for test only rx
	    end else if(o_Mode_en)begin
            s_mode      <= o_Mode;	   
	    end else begin 
	        s_mode       <= s_mode;
	    end 
    end  

always@(posedge o_x_clk_100M)
    begin 
        if(o_x_rst_100M) 
	       vio_mode_en_r       <= 1'b0;    //正常工作，时隙控制
	    else 
	       vio_mode_en_r       <= vio_mode_en;
    end  

   wire                              s_TR_SW_rx     ;    //A6    active low
   
   
/***********************************************************************************************************************
*
*                                        默认频点设置
*
***********************************************************************************************************************/   
   
reg   FPGA_PZ_SPI_LD_r;
always@(posedge o_x_clk_100M)begin 
	//FPGA_PZ_SPI_LD_r<=FPGA_PZ_SPI_LD;
	FPGA_PZ_SPI_LD_r<=o_cfg_done;
end    

reg   [9:0]  cnt;
always@(posedge o_x_clk_100M)begin 
	if(o_x_rst_100M)begin 
	    cnt<=10'b0;
	end
    else if(cnt>=10'd256) begin
	    cnt  <=  cnt;
	end else if(FPGA_PZ_SPI_LD_r) begin
	    cnt<= cnt+1'b1;
	end
	else begin
	    cnt<=10'b0;
	end
end  
  
always@(posedge o_x_clk_100M)
    begin 
        if(o_x_rst_100M)begin 
			RF_EN          <= 1'b1;   //0：低功耗模式  1: 正常模式
			SW_CTRL        <= s_sw_ctrl;   //0:rx 1:tx 
			slot_txnrx     <= 1'b0;
			slot_enable    <= 1'b0;
			TR_SW_tx       <= 1'b1; 
			TR_SW_rx       <= 1'b1; 
			i_tx_en        <= 1'b0;
			i_rx_en        <= 1'b0;
        end else begin 
            case(s_mode)
				0: begin        RF_EN   <= 1'b0;   SW_CTRL    <= 1'b0;          slot_txnrx     <= 1'b0;          slot_enable    <= 1'b0;             TR_SW_tx <= 1'b1;        TR_SW_rx  <= 1'b1;           i_tx_en        <= 1'b0; 		  i_rx_en        <= 1'b0;end     //低功耗，
				1: begin
					RF_EN          <= 1'b1;  
					SW_CTRL        <= s_sw_ctrl;     
					slot_txnrx     <= s_slot_txnrx;  
					slot_enable    <= s_slot_enable ;   
					TR_SW_tx       <= s_TR_SW_tx;  
					TR_SW_rx       <= s_TR_SW_rx;    
					if(FPGA_PZ_SPI_LD_r)begin		//正常模式后等射频准备好后开启9361		
						i_tx_en        <= 1'b1; 		  
						i_rx_en        <= 1'b1;
					end
					else begin
						i_tx_en        <= i_tx_en; 		  
						i_rx_en        <= i_rx_en;
					end
			    end     //正常工作，时隙控制
				2: begin        RF_EN   <= 1'b1;   SW_CTRL    <= 1'b0;          slot_txnrx     <= 1'b0;          slot_enable    <= 1'b1;             TR_SW_tx <= 1'b1;        TR_SW_rx  <= 1'b0;           i_tx_en        <= 1'b0; 		  i_rx_en        <= 1'b1;end     //正常工作，三态开关常接收
				3: begin        RF_EN   <= 1'b1;   SW_CTRL    <= 1'b1;          slot_txnrx     <= 1'b1;          slot_enable    <= 1'b0;             TR_SW_tx <= 1'b0;        TR_SW_rx  <= 1'b1;           i_tx_en        <= 1'b1; 		  i_rx_en        <= 1'b0;end     //正常工作，三态开关常发送
				default: begin  RF_EN   <= 1'b1;   SW_CTRL    <= s_sw_ctrl;     slot_txnrx     <= 1'b0;          slot_enable    <= 1'b0;             TR_SW_tx <= 1'b1;        TR_SW_rx  <= 1'b1;             end 
			endcase                                                                                                                                                
        end 
    end   
  
  
  //assign       TR_SW_tx_en =  ~TR_SW_tx  ;  	
  //assign	     TR_SW_rx_en =  ~TR_SW_rx  ;
  // tx  TR_TX_en_TR_SW_tx_en_TR_SW_rx_en=101;
  // rx  TR_TX_en_TR_SW_tx_en_TR_SW_rx_en=100;

  always@(posedge o_x_clk_100M)
  begin 
      if(o_x_rst_100M)begin   
          TR_SW_rx_en	 <= 1'b1; 
          TR_TX_en       <= 1'b0;
          TR_SW_tx_en    <= 1'b1;
	  end else begin 
	    //  if((TR_SW_tx==1'b1) && (TR_SW_rx==1'b1))begin 
        //      TR_SW_rx_en	 <= 1'b1; 
        //      TR_TX_en       <= 1'b0;
        //      TR_SW_tx_en    <= 1'b1;
		//  end else if(TR_SW_tx==1'b0)begin 
		  if(TR_SW_tx==1'b0)begin 
              TR_SW_rx_en	 <= 1'b1; 
              TR_TX_en       <= 1'b1;
              TR_SW_tx_en    <= 1'b0;		  
		  end else if(TR_SW_rx==1'b0)begin 
              TR_SW_rx_en	 <= 1'b0; 
              TR_TX_en       <= 1'b0;
              TR_SW_tx_en    <= 1'b1;		  
		  end else begin 
              TR_SW_rx_en	 <= 1'b1; 
              TR_TX_en       <= 1'b0;
              TR_SW_tx_en    <= 1'b1;
		  end 
	  end 
  end 

time_slot time_slot_inst (
	.i_clk			     	        (  o_x_clk_100M       ),	//  100MHz
	.i_rst					        (  o_x_rst_100M       ),    //
								 
    .i_slot_start                   (  1'b0               ),    // as master slot enbale signal 
    .o_slot_txen                    (  o_slot_txen        ),   // mster tx enbale 
	// .i_dac_start                    (  o_pass_start       ),
	.i_dac_start                    (  resp_pass_done     ),   //无线数据校验成功信号，从检测到主设备的一个包后启动发送，直到发送结束
    .i_dac_end                      (  phy_dac_end        ),
	.o_dac_rdy                      (  s_dac_rdy          ),
    //9361 rx tx enbale 
	.o_txnrx                        (  s_slot_txnrx       ),   //  tx
	.o_enable                       (  s_slot_enable      ),   //  rx
	////ad ouput  rx tx tri state sw                      
	.o_sw_ctrl                      (  s_sw_ctrl          ),   // 0: rx   1: tx
	////anti rx tx sw                                     
	////anti rx tx sw                                     
	.o_tr_sw_rx                     (  s_TR_SW_rx         ),  // active low
	.o_tr_sw_tx                     (  s_TR_SW_tx         )   // active low
    );  
/***********************************************************************************************************************
*
*                                        射频控制模块
*
***********************************************************************************************************************/	
	
    wire            tr_en       ;  //也就是RF_EN,由工作模式控制
 
	wire                       [15:0]       lmx_ftw   ;
	wire                                    lmx_ftw_en;
	assign                  lmx_ftw    = s_ftw+16'h3264;
	assign                  lmx_ftw_en = s_ftw_en;
 //   (*mark_debug="true"*)   reg             LowPwr_RstN ;  //低功耗模式到正常模式后需要复位
 //   (*mark_debug="true"*)   reg             LowPwr_En   ;  //低功耗模式到正常模式后需要复位
  //  (*mark_debug="true"*)   reg[3:0]        LowPwr_En_r ;  //低功耗模式到正常模式后需要复位
  //  (*mark_debug="true"*)   reg             RF_EN_r     ; 
lmx2594_top lmx2594_top_inst
   (
     .sys_clk                       (  o_x_clk_100M              ),        //input 时钟信号，100MHz
   //  .rst_n                         (  (~o_x_rst_100M)&LowPwr_RstN    ),        //input 复位信号，低有效  当低功耗到正常的时候，需要产生复位信号
     .rst_n                         (  (~o_x_rst_100M)           ),        //input 复位信号，低有效  当低功耗到正常的时候，需要产生复位信号(模块自己处理)
     .lmx2594_sen                   (  FPGA_PZ_SPI_SEN           ),        //output
     .lmx2594_sck                   (  FPGA_PZ_SPI_CLK           ),        //output
     .lmx2594_sdi                   (  FPGA_PZ_SPI_SDI           ),        //output
     .lmx2594_ld                    (  FPGA_PZ_SPI_LD            ),        //input 
     .tr_en                         (  RF_EN                     ),        //input    LMX2594 电源使能  1--使能  0--关闭
	 .LD_DELAY                      (  32'd4600000               ),        //锁定检测延时，例如：LD_DELAY = 100，则表示延时1us		 
     .freq_value                    (  lmx_ftw                   ),        //input [15:0] LMX2594 更新频率值，单位MHz，步进1MHz，16'd12900，表示更新频率为12.9GHz
     .freq_valid                    (  lmx_ftw_en                )         //input  LMX2594频率更新使能，高电平有效，在sys_clk时钟下一个时钟周期可以识别，该信号不能一直为高电平，否则一直刷新信号
   );
   (*mark_debug="true"*) reg[31:0] rf_cnt;
always@(posedge o_x_clk_100M)begin 
    if(o_x_rst_100M)begin 
	    rf_cnt       <= 32'd0;   
	end
	else if (RF_EN==1'b1) begin
	    rf_cnt       <= rf_cnt+1'b1;  
    end		
	else begin
	    rf_cnt       <= 32'd0;   
	end  
end  
always@(posedge o_x_clk_100M)
	begin 
	   if(o_x_rst_100M)begin 
	       s_ftw            <= 16'd0   ;
	       s_ftw_en         <= 1'b0    ;
		   vio_ftw_en_r     <= 1'b0    ;
		//   RF_EN_r          <= 1'b0    ;
		//   LowPwr_RstN      <= 1'b1    ;
		 //  LowPwr_En        <= 1'b1    ;
		//   LowPwr_En_r      <= 4'b1111;
	   end else begin 
	   //    RF_EN_r          <= RF_EN;
	        vio_ftw_en_r     <= vio_ftw_en;
		//   LowPwr_En_r      <= {LowPwr_En_r[2:0],LowPwr_En};
		//   LowPwr_RstN      <= &LowPwr_En_r;
		    if(~vio_ftw_en_r&vio_ftw_en)begin 
	           s_ftw            <= vio_ftw   ;
	           s_ftw_en         <= 1'b1    ;	
//		    end else if(cnt==10'd255)begin
//	           s_ftw            <= s_ftw   ;
//	           s_ftw_en         <= 1'b1    ;				   
		    end else if(o_FTW_en)begin
	           s_ftw            <= o_FTW   ;
	           s_ftw_en         <= 1'b1    ;			   
		    end else begin 
		       s_ftw_en         <= 1'b0    ;	
		    end 
		   //////
		 //  if(~RF_EN_r&RF_EN)
		 //      LowPwr_En <= 1'b0;
		 //  else 
		 //      LowPwr_En <= 1'b1;
	    end 
	end 
   
   ////////////////////////射频控制模块end   

   (*mark_debug="true"*)reg[31:0]     rx_cnt;
  ///////////////实际测试的时间为18180ns=18us
always@(posedge o_x_clk_100M )
    begin 
        if(o_x_rst_100M|vio_cnt_rst)begin 
	        rx_cnt  <= 0;
	    end else if(resp_pass_done)begin 
	        rx_cnt  <= 0;
	    end else if(phy_adc_start) begin 
	        rx_cnt  <=1;	   
	    end else if(rx_cnt>=1) begin 
	   	    rx_cnt  <= rx_cnt+ 1;	 
	    end else begin 
	        rx_cnt  <= 0;
	    end 
    end 
	
   (*mark_debug="true"*)reg[31:0]          slave_tx_cnt;
   (*mark_debug="true"*)    reg            phy_dac_end_r;
   (*mark_debug="true"*)    reg            phy_dac_end_r1;
   
always@(posedge o_x_clk_100M )begin 
    if(o_x_rst_100M)begin 
		phy_dac_end_r  <=1;	   
		phy_dac_end_r1 <=1;	   
	end else begin 
		phy_dac_end_r  <= phy_dac_end;
		phy_dac_end_r1 <= phy_dac_end_r;
	end
end 
  ///////////////实际测试结果是否正确
always@(posedge o_x_clk_100M )
    begin 
        if(o_x_rst_100M|vio_cnt_rst)begin 
	       slave_tx_cnt  <= 0;
	    end else if(~phy_dac_end_r1&phy_dac_end_r)begin    //发送多少个包
		   slave_tx_cnt  <= slave_tx_cnt + 1;
	    end else begin 
	       slave_tx_cnt  <= slave_tx_cnt;
	    end 
    end 


   (*mark_debug="true"*)reg[31:0]     slave_rx_cnt;
  ///////////////实际测试结果是否正确
always@(posedge o_x_clk_100M )
    begin 
        if(o_x_rst_100M|vio_cnt_rst)begin 
	       slave_rx_cnt  <= 0;
	    end else if(resp_pass_done)begin    //正确接收的前导符有几个
	       slave_rx_cnt  <= slave_rx_cnt + 1;
	    end else begin 
	       slave_rx_cnt  <= slave_rx_cnt;
	    end 
    end 
   

   (*mark_debug="true"*)reg[31:0]     rxtx_time;
   (*mark_debug="true"*)reg[31:0]     rx_time;
   (*mark_debug="true"*)reg[31:0]     tx_time;
   (*mark_debug="true"*)reg   TR_SW_tx_r;
   (*mark_debug="true"*)reg   TR_SW_rx_r;
  
always@(posedge o_x_clk_100M )
    begin 
        if(o_x_rst_100M|vio_cnt_rst)begin 
	       TR_SW_tx_r  <= 0;
		   TR_SW_rx_r  <= 0;
	    end else  begin 
	       TR_SW_tx_r  <= TR_SW_tx;
		   TR_SW_rx_r  <= TR_SW_rx;
	    end 
    end  
  
  
   /////////////////////////////////////
   //实际测试时间
   /////////////////////////////////////   
always@(posedge o_x_clk_100M )
    begin 
        if(o_x_rst_100M|vio_cnt_rst)begin 
	       rxtx_time  <= 0;
	    end else if(~TR_SW_tx_r&TR_SW_tx)begin //接收结束
	       rxtx_time  <= 0;
	    end else if(~TR_SW_rx&TR_SW_rx_r) begin //启动接收
	       rxtx_time  <=1;	   
	    end else if(rxtx_time>=1) begin 
	   	   rxtx_time  <= rxtx_time+ 1;	 
	    end else begin 
	       rxtx_time  <= 0;
	    end 
    end 
	
always@(posedge o_x_clk_100M )
    begin 
        if(o_x_rst_100M|vio_cnt_rst)begin 
	       tx_time  <= 0;
	    end else if(~TR_SW_tx&TR_SW_tx_r)begin 
	       tx_time  <= 0;
	    end else begin 
	   	   tx_time  <= tx_time+ 1;	 
	    end 
    end 
	
always@(posedge o_x_clk_100M )
    begin 
        if(o_x_rst_100M|vio_cnt_rst)begin 
	       rx_time  <= 0;
	    end else if(~TR_SW_rx&TR_SW_rx_r)begin 
	       rx_time  <= 0;
	    end else begin 
	   	   rx_time  <= rx_time+ 1;	 
	    end 
    end    
   
endmodule
