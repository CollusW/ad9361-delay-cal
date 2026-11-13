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
      // v1.2.1: LMX2594 射频板 PLL 未在本工程使用（引脚约束已在 AD9361_IO.xdc 中注释），
      //         对应 wire 随 lmx2594_top 例化一并移除。
      // v1.2.1: 422 透传链已移除，TX 引脚保持 UART 空闲电平（高）
      assign                                 FPGA_422_TX                     = 1'b1;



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
	wire                  i_zj_en               ;//zj回复使能	 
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
        .i_src_en                       ( 1'b0                                 ),
        .i_src                          ( 8'd0                                 ),
        //////////////////////zi回复信息（v1.2.1: 422 自检请求通道已移除）
        .i_zj_en                        ( 1'b0                                 ),
        .i_zj_clk                       ( o_x_clk_100M                          ),
        .o_txrxlck_vld                  ( i_zj_en                               ),
        .o_txrxlck                      ( {i_adrx_LCK,i_adtx_LCK}               )
	    
    );
	
/***********************************************************************************************************************
*
*                                   PHY  (v1.2.1: 已移除)
*
*  v1.2.0 及之前此处例化加密网表 DataLinkPhy_Top（.edf，来自外部工程、无授权声明）。
*  本库用于 9361 与 FPGA 之间的 LVDS 接口 / 采样延迟校准：
*    - TX 扫描走 9361 内部 PRBS 发生器（AD9361TxTypeCtrl: tx_type=4）
*    - RX 扫描走 9361 内部 BIST + ad9361_prbs_chk
*  两条链路都不经过该物理层，故顶层不再例化它，用户数据通路停零。
*  若日后恢复 422 数据业务，请从受控渠道取得网表后重新引入，勿提交进仓库。
*
***********************************************************************************************************************/
   assign    s_dac_i                = 12'd0;
   assign    s_dac_q                = 12'd0;

   // 时隙使能（time_slot 驱动；原与 PHY 段同处声明，删 PHY 时一并保留在此）
   (*mark_debug="true"*)reg          slot_txnrx         ;
   (*mark_debug="true"*)reg          slot_enable        ;
   wire                              s_slot_txnrx       ;
   wire                              s_slot_enable      ;



    assign   i_ftw_word   =  	{4'd0,s_ftw[15:8]};
    assign   i_ftw_en     =     s_ftw_en;	
		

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
	// v1.2.1: 422 收包链移除后无 resp_pass_done，切换状态机不启动，
	//         ANT_SW 保持复位默认值 0（天线 0），与 v1.2.0 未下发 422 指令时一致
	.resp_pass_done         (1'b0           ),

	.i_TR_SEL               (8'd0           ),
	.i_TR_SEL_en            (1'b0           ),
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
	// v1.2.1: 422 收包链已移除，时隙状态机没有启动/结束事件，保持默认接收态
    .i_dac_start                    (  1'b0               ),
    .i_dac_end                      (  1'b0               ),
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
	
   // v1.2.1: lmx2594_top 例化已移除。该模块是 TI LMX2594 PLL 的 SPI 配置器，
   //         本仓库中顶层端口与引脚约束均已注释、最终网表里亦被优化掉，
   //         连同其加密网表 lmx2594_top.edf 一并从本库移除。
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
