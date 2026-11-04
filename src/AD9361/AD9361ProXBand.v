`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2023/05/16 11:29:51
// Design Name: 
// Module Name: AD9361Pro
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


module AD9361ProXBand
    (
        // config clk
    
        input                                     i_clk_cfg                     ,
        input                                     i_rst_cfg                     ,
        
        // data clk
        
        input                                     i_clk_data                    ,
        input                                     i_rst_data                    ,
        
        // sampling clk

        input                                     i_clk_smp                     ,
        input                                     i_rst_smp                     ,

        // ad9361 reset

        output                                    o_ad9361_rstn                 ,
        
        // ad9361 rx/tx
        
        output                                    o_tx_ch_en                    ,
        output                                    o_rx_ch_en                    ,

        // ad9361 feedback clk

        output                                    o_fb_clk_p                    ,
        output                                    o_fb_clk_n                    ,
        
        // the beginning of ad9361 each rx frame
        
        input                                     i_rx_frame_p                  ,
        input                                     i_rx_frame_n                  ,

        // the beginning of ad9361 each tx frame

        output                                    o_tx_frame_p                  ,
        output                                    o_tx_frame_n                  ,

        // ad9361 rx data bus
        
        input                 [5   : 0]           i_rx_din_p                    ,
        input                 [5   : 0]           i_rx_din_n                    ,
        
        // ad9361 tx data bus
        
        output                [5   : 0]           o_tx_dout_p                   ,
        output                [5   : 0]           o_tx_dout_n                   ,

        // ad9361 spi interface
        
        output                                    o_spi_csn                     ,
        output                                    o_spi_sclk                    ,
        output                                    o_spi_sdin                    ,
        input                                     i_spi_sdout                   ,
        
        // CTRL
        
        input                 [7   : 0]           i_ctrl_out                    ,
        output                [3   : 0]           o_ctrl_in                     ,  
        
        // adc
        
        output                [11  : 0]           o_adc_i                       ,
        output                [11  : 0]           o_adc_q                       ,
        
        // dac
        
        input                 [11  : 0]           i_dac_i                       ,
        input                 [11  : 0]           i_dac_q                       ,
        
        // ad9361 config done
        
        output                                    o_cfg_done                    ,
		
        input[11:0]                               i_ftw_word                    ,
        input                                     i_ftw_en                      ,				
        
        // rx/tx en
        
        input                                     i_tx_en                       ,
        input                                     i_rx_en                       ,
         /////////////////////发送源控制
        input                                     i_src_en                      ,                 
        input    [7:0]                            i_src                         ,	//0：正常信号源1：单音信号源 2：qpsk信号源	 
        //////////////////////zi回复信息       
        // freq config
        input                                     i_zj_en                       ,                 
        input                                     i_zj_clk                      ,
(*mark_debug="true"*)		output  reg                               o_txrxlck_vld                 ,
(*mark_debug="true"*)		output  reg[1:0]                          o_txrxlck                     
    
    );

    reg                                freq_spi_wdata_valid                    ;
    reg            [23  : 0]           freq_spi_wdata                          ;

    wire                                spi_wdata_valid                         ;
    wire            [23  : 0]           spi_wdata                               ;

(*mark_debug="true"*)    wire                                spi_rdata_valid                         ;
    wire            [7   : 0]           spi_rdata                               ;
    
    wire                                spi_ready                               ;
    
    wire            [11  : 0]           ch1_adc_i                               ;
    wire            [11  : 0]           ch1_adc_q                               ;

/***********************************************************************************************************************
*
*                                       VIO
*
***********************************************************************************************************************/
(*mark_debug="true"*)reg              tx_rx_lck_flag;
    wire                                vio_rtx_ctrl                            ;
    wire                                vio_tx_en                               ;
    wire                                vio_rx_en                               ;
    wire            [7   : 0]           vio_tx_type                             ;
    wire            [31  : 0]           vio_tx_tone_fcw                         ;
    wire                                vio_spi_ctrl                            ;
    wire                                 vio_spi_wdata_valid                     ;
    wire            [23  : 0]            vio_spi_wdata                           ;
    wire                                vio_add_gain                            ;
    wire                                vio_sub_gain                            ;
    
    VIO_AD9361 VIO_AD9361
    (
        .clk                            ( i_clk_cfg                             ),
        .probe_out0                     ( vio_rtx_ctrl                          ),
        .probe_out1                     ( vio_tx_en                             ),
        .probe_out2                     ( vio_rx_en                             ),
        .probe_out3                     ( vio_tx_type                           ),
        .probe_out4                     ( vio_tx_tone_fcw                       ),
        .probe_out5                     ( vio_spi_ctrl                          ),
        .probe_out6                     ( vio_spi_wdata_valid                   ),
        .probe_out7                     ( vio_spi_wdata                         ),
        .probe_out8                     ( vio_add_gain                          ),
        .probe_out9                     ( vio_sub_gain                          ),
        .probe_in0                      ( spi_rdata                             )
    );
    
    assign o_ctrl_in = {vio_sub_gain,vio_add_gain,vio_sub_gain,vio_add_gain};
    wire            [11  : 0]           dac_i                                   ;
    wire            [11  : 0]           dac_q                                   ;
    ILA_AD9361 ILA_AD9361
    (
        .clk                            ( i_clk_smp                             ),
        .probe0                         ( o_adc_i                               ),
        .probe1                         ( o_adc_q                               ),
        .probe2                         ( ch1_adc_i                             ),
        .probe3                         ( ch1_adc_q                             ),
        .probe4                         ( dac_i                                 ),
        .probe5                         ( dac_q                                 ),
        .probe6                         ( i_tx_en                               )
    );

/***********************************************************************************************************************
*
*                          Rx Delay Scan : PRBS Checker + vio_tune (2026-10-30, WorkBuddy-GLM)
*                          仅追加例化, 不改动任何原有逻辑; 业务态 i_chk_en=0, 误码不计数
*
***********************************************************************************************************************/
    wire                                  tune_chk_clr                        ;
    wire                                  tune_chk_en                         ;

    wire            [31   : 0]            tune_err_ch1                        ;
    wire                                  tune_oos_ch1                        ;
    wire                                  tune_lock_ch1                       ;
    wire                                  tune_iqm_ch1                        ;

    wire            [31   : 0]            tune_err_ch2                        ;
    wire                                  tune_oos_ch2                        ;
    wire                                  tune_lock_ch2                       ;
    wire                                  tune_iqm_ch2                        ;

    ad9361_prbs_chk u_prbs_chk_ch1
    (
        .i_clk_smp                      ( i_clk_smp                             ),
        .i_rst_smp                      ( i_rst_smp                             ),
        .i_chk_clr                      ( tune_chk_clr                         ),
        .i_chk_en                       ( tune_chk_en                          ),
        .i_data_i                       ( ch1_adc_i                             ),
        .i_data_q                       ( ch1_adc_q                             ),
        .o_err_cnt                      ( tune_err_ch1                         ),
        .o_oos                          ( tune_oos_ch1                         ),
        .o_lock                         ( tune_lock_ch1                        ),
        .o_iq_match                     ( tune_iqm_ch1                         )
    );

    ad9361_prbs_chk u_prbs_chk_ch2
    (
        .i_clk_smp                      ( i_clk_smp                             ),
        .i_rst_smp                      ( i_rst_smp                             ),
        .i_chk_clr                      ( tune_chk_clr                         ),
        .i_chk_en                       ( tune_chk_en                          ),
        .i_data_i                       ( o_adc_i                               ),
        .i_data_q                       ( o_adc_q                               ),
        .o_err_cnt                      ( tune_err_ch2                         ),
        .o_oos                          ( tune_oos_ch2                         ),
        .o_lock                         ( tune_lock_ch2                        ),
        .o_iq_match                     ( tune_iqm_ch2                         )
    );

    // 双通道误码求和(33bit 截取低 32bit, 各通道计数本身已饱和)
    wire            [32   : 0]            tune_err_sum                        ;
    assign  tune_err_sum = {1'b0, tune_err_ch1} + {1'b0, tune_err_ch2};

    // 状态汇总: {oos2, oos1, lock2, lock1, iqm2, iqm1, 2'b00}
    wire            [7    : 0]            tune_status                         ;
    assign  tune_status = { tune_oos_ch2  , tune_oos_ch1  ,
                            tune_lock_ch2 , tune_lock_ch1 ,
                            tune_iqm_ch2  , tune_iqm_ch1  ,
                            2'b00 };

    vio_tune vio_tune
    (
        .clk                            ( i_clk_smp                             ),
        .probe_out0                     ( tune_chk_clr                         ),
        .probe_out1                     ( tune_chk_en                          ),
        .probe_in0                      ( tune_err_sum[31:0]                   ),
        .probe_in1                      ( tune_status                           )
    );

///////////////////////////////////////////////////////////////////////////////////////////////////
(*mark_debug="true"*)	        reg[11:0]                               Freq_word           ;
(*mark_debug="true"*)	        reg                                     Freq_updata_t       ;
(*mark_debug="true"*)	        reg                                     Freq_updata_r       ;	
(*mark_debug="true"*)	        reg[11:0]                               r_ftw_word          ;
(*mark_debug="true"*)	        reg                                     r_ftw_en            ;
(*mark_debug="true"*)	        reg[3:0]                                Freq_fsm            ;
(*mark_debug="true"*)	        reg[15:0]                               cnt_time            ;
(*mark_debug="true"*)	        wire[23:0]                              hop_spi_wdata       ;
(*mark_debug="true"*)	        wire                                    hop_spi_wdata_valid ;
(*mark_debug="true"*)	        wire                                    TrFreqData_cfg_end  ;

//oco  fifo consider later............

wire           oco_wr_rst_busy;
wire           oco_rd_rst_busy;
wire           oco_full;
wire           oco_empty;
wire           oco_rd_en;
wire[11:0]     oco_dout;

fifo_ftw_oco fifo_ftw_oco
 (
  .rst           (i_rst_cfg  ),                  // input wire rst
  .wr_clk        (i_zj_clk   ),            // input wire wr_clk
  .rd_clk        (i_clk_cfg  ),            // input wire rd_clk
  .din           (i_ftw_word ),                  // input wire [11 : 0] din
  .wr_en         (i_ftw_en   ),              // input wire wr_en
  .rd_en         (oco_rd_en      ),              // input wire rd_en
  .dout          (oco_dout       ),                // output wire [11 : 0] dout
  .full          (oco_full       ),                // output wire full
  .empty         (oco_empty      ),              // output wire empty
  .wr_rst_busy   (oco_wr_rst_busy),  // output wire wr_rst_busy
  .rd_rst_busy   (oco_rd_rst_busy)  // output wire rd_rst_busy
);

assign  oco_rd_en = ~oco_empty;


always@(posedge  i_clk_cfg)
begin 
	 if(i_rst_cfg)begin 
	     r_ftw_word     <= 12'd0;
		 r_ftw_en       <= 1'b0;
	 end else if(oco_rd_en)begin 
	     r_ftw_word     <= oco_dout ;
		 r_ftw_en       <= 1'b1   ;
	 end else begin 
		 r_ftw_en       <= 1'b0;
	 end 
end 


always@(posedge  i_clk_cfg)
begin 		
	 if(i_rst_cfg)begin 
         Freq_fsm       <=  4'd0;
         Freq_word      <= 12'd0;		 
         Freq_updata_t	<= 1'b0;	 
         Freq_updata_r	<= 1'b0;	 
		 cnt_time      <= 16'd0;
		 
	 end else 
	     case(Freq_fsm)
		 4'd0: begin 
		          if(r_ftw_en)begin 
                       Freq_fsm         <=  4'd1;
                       Freq_word        <= r_ftw_word;		 
                       Freq_updata_t	<= 1'b1;	 
                       Freq_updata_r	<= 1'b0;
                  end else begin 
                       Freq_fsm       <=  Freq_fsm;
                       Freq_word      <=  Freq_word;		 
                       Freq_updata_t	<= 1'b0;	 
                       Freq_updata_r	<= 1'b0;				  
                  end 				  
		         
		       end 
		 4'd1: begin//tx wait 
		           if(cnt_time>= 16'd10)begin 
				         Freq_updata_t	  <= 1'b0;
						 cnt_time         <= 16'd0;
						 Freq_fsm         <=  4'd2;
				   end else begin
						 cnt_time         <= cnt_time + 1'b1;
						 Freq_fsm         <=  Freq_fsm;				   
				   end 
		       end 
		 4'd2: begin //tx end
		            if(TrFreqData_cfg_end)begin 
					      Freq_fsm         <=  4'd3;
					end else begin 
					     Freq_fsm  <= Freq_fsm;
					end 
		       end 
		 4'd3: begin 
		           if(cnt_time >= 1000)begin //10us
				        Freq_fsm  <=  4'd4;
						cnt_time  <=  16'd0;
				   end else begin 
				        cnt_time         <= cnt_time + 1'b1;
				        Freq_fsm  <= Freq_fsm; 
				   end 
				   ///////////
				   if(cnt_time >=990)
				       Freq_updata_r	<= 1'b1;
				   else 
				       Freq_updata_r	<= 1'b0;  
		       end 
		 4'd4: begin 
		            Freq_updata_r	<= 1'b0;
		            if(TrFreqData_cfg_end)begin 
					      Freq_fsm         <=  4'd0;
					end else begin 
					     Freq_fsm  <= Freq_fsm;
					end 		 
		       end 
		 default: begin 
                     Freq_fsm       <=  4'd0;
                     Freq_word      <= 12'd0;		 
                     Freq_updata_t	<= 1'b0;	 
                     Freq_updata_r	<= 1'b0;	 
		             cnt_time      <= 16'd0;		 
		          end 
		 endcase
end 

/***********************************************************************************************************************
*
*                                hop freq  Config AD9361
*
***********************************************************************************************************************/

Hop_Freq  Hop_Freq(


    .i_clk_cfg                     ( i_clk_cfg                ),
    .i_rst_cfg                     ( i_rst_cfg                ),
                                                            
	.TrFreqData                    (  Freq_word               ),
	.TrFreqDValid_t                (  Freq_updata_t           ),				
	.TrFreqDValid_r                (  Freq_updata_r           ),	
	.TrFreqData_cfg_end            (  TrFreqData_cfg_end      ),
	 
	 
    .ad9361_cfg_done               (  o_cfg_done              ), 					//AD9361配置完成标志
	.ad9361_spi_rdy                (  spi_ready               ),					//SPI的Busy标记
	//.ad9361_spi_rdy                (  o_spi_ready        ),					//SPI的Busy标记
    // .spi_rdata                     (  spi_rdata               ), 							//读取寄存器值
    .spi_wdata                     (  hop_spi_wdata           ), 				//配置数据
    .spi_wdata_valid               (  hop_spi_wdata_valid     ) 				//配置使能	

);		
/***********************************************************************************************************************
*
*                                   Config AD9361
*
***********************************************************************************************************************/

    AD9361CfgRegXBand AD9361CfgRegXBand
    (
        .CLK                            ( i_clk_cfg                             ),
        .SRST                           ( i_rst_cfg                             ),
        
        .SPI_CSN                        ( o_spi_csn                             ),
        .SPI_SCLK                       ( o_spi_sclk                            ),
        .SPI_SDIN                       ( o_spi_sdin                            ),
        .SPI_SDOUT                      ( i_spi_sdout                           ),
        
        .CONFG_DONE                     ( o_cfg_done                            ),
        
        .RESETn                         ( o_ad9361_rstn                         ),
        
        .VIO_SPI_DATA                   ( spi_wdata                             ),
        .VIO_SPI_EN                     ( spi_wdata_valid                       ),
        .SPI_DQ                         ( spi_rdata                             ),
        .SPI_DQ_EN                      ( spi_rdata_valid                       ),
        .SPI_RDY                        ( spi_ready                             )
    );
    
//    assign spi_wdata       = vio_spi_ctrl ? vio_spi_wdata : freq_spi_wdata;
//    assign spi_wdata_valid = vio_spi_ctrl ? vio_spi_wdata_valid : freq_spi_wdata_valid;
	
//tx_rx_lck_flag
    assign spi_wdata       = vio_spi_ctrl ? vio_spi_wdata       : (tx_rx_lck_flag? freq_spi_wdata       :hop_spi_wdata      );
    assign spi_wdata_valid = vio_spi_ctrl ? vio_spi_wdata_valid : (tx_rx_lck_flag? freq_spi_wdata_valid :hop_spi_wdata_valid);
	
	
//////zj读取接收和发送本振时钟的锁定状态/////////////////////////////////////
//SPIRead	247	// Check RX RF PLL lock status (0x247[1]==1 is locked)
//SPIRead	287	// Check TX RF PLL lock status (0x287[1]==1 is locked)
(*mark_debug="true"*)reg[2:0]    zj_st;
reg[7:0]    zj_en_r;   //协议端
reg         zj_en_r1;  //协议端
(*mark_debug="true"*)reg[7:0]    s_zj_en;   //配置端
(*mark_debug="true"*)reg[3:0]    zj_rd_en;   //配置端
(*mark_debug="true"*)reg[1:0]    tx_rx_lck;
(*mark_debug="true"*)reg         tx_rx_lck_en;
//        input                                     i_zj_en                       ,                 
//        input                                     i_zj_clk                  
always@(posedge  i_zj_clk)
begin 
    zj_en_r <= {zj_en_r[6:0],i_zj_en};
	zj_en_r1 <= |zj_en_r;
end 

//////产生自检读使能

always@(posedge  i_clk_cfg)
begin 
    s_zj_en <= {s_zj_en[6:0],zj_en_r1};
	if(~s_zj_en[7]&s_zj_en[6])
	    zj_rd_en  <= 1'b1;
	else 
	    zj_rd_en  <= 1'b0;
end 


always@(posedge  i_clk_cfg)
begin 		
	 if(i_rst_cfg)
         tx_rx_lck_flag   <= 1'b0;
	 else if((zj_st==3)&& (spi_rdata_valid==1'b1))
	     tx_rx_lck_flag   <= 1'b0;
     else if(~s_zj_en[3]&s_zj_en[2])
	     tx_rx_lck_flag   <= 1'b1;
	 else 
	     tx_rx_lck_flag  <= tx_rx_lck_flag; 
end 

always@(posedge  i_clk_cfg)
begin 		
	 if(i_rst_cfg)begin
	     zj_st                <= 3'd0      ;
		 freq_spi_wdata_valid <= 1'b0      ;
		 freq_spi_wdata       <= 24'h000000;
		 tx_rx_lck            <= 2'b00     ;
		 tx_rx_lck_en         <= 1'b0      ;
	 end else begin  
	    case(zj_st)
		3'd0:  begin 
		       tx_rx_lck_en          <= 1'b0       ;
		       if(zj_rd_en)begin   //读取rx clk lock
	               zj_st                <= 3'd1       ;
		           freq_spi_wdata_valid <= 1'b1       ;
		           freq_spi_wdata       <= 24'h024700 ;
		       end else begin  
			       zj_st                 <= zj_st;
				   freq_spi_wdata_valid  <= 1'b0       ; 
			   end 
		    end 
		3'd1:  begin 
		       if(spi_rdata_valid)begin   //读取tx clk lock
	               zj_st                 <= 3'd2       ;
		           freq_spi_wdata_valid  <= 1'b1       ;
		           freq_spi_wdata        <= 24'h028700 ;
				   tx_rx_lck[0]          <= spi_rdata[1];
		       end else begin            
			       freq_spi_wdata_valid  <= 1'b0       ; 
			       zj_st                 <= zj_st;
			   end 
		    end 
		3'd2:begin 
		        zj_st  <= 3'd3;
             end 		
		3'd3:  begin 
			   freq_spi_wdata_valid  <= 1'b0       ; 
		       if(spi_rdata_valid)begin   //读取tx clk lock
			   	   tx_rx_lck[1]          <= spi_rdata[1];
				   tx_rx_lck_en          <= 1'b1        ;
	               zj_st                 <= 3'd0        ;				   
		       end else begin       
                   tx_rx_lck_en          <= 1'b0        ;			   
			       zj_st                 <= zj_st;
			   end 
		    end 	
        default: begin 
	                 zj_st                <= 3'd0      ;
		             freq_spi_wdata_valid <= 1'b0      ;
		             freq_spi_wdata       <= 24'h000000;
		             tx_rx_lck            <= 2'b00     ;
		             tx_rx_lck_en         <= 1'b0      ;
                 end 
        endcase 				 
	 end 
end 
	
wire   full          ;
wire   empty         ;
wire   wr_rst_busy   ;
wire   rd_rst_busy   ;
(*mark_debug="true"*)wire   rd_en         ;
(*mark_debug="true"*)wire[1:0]   dout          ;
fifo_zjclklck fifo_zjclklck_inst (
  .rst           (  1'b0             ),           // input wire rst
  .wr_clk        (  i_clk_cfg        ),           // input wire wr_clk
  .rd_clk        (  i_zj_clk         ),           // input wire rd_clk
  .din           (  tx_rx_lck        ),           // input wire [1 : 0] din
  .wr_en         (  tx_rx_lck_en     ),           // input wire wr_en
  .rd_en         (  rd_en            ),           // input wire rd_en
  .dout          (  dout             ),           // output wire [1 : 0] dout
  .full          (  full             ),           // output wire full
  .empty         (  empty            ),           // output wire empty
  .wr_rst_busy   (  wr_rst_busy      ),           // output wire wr_rst_busy
  .rd_rst_busy   (  rd_rst_busy      )            // output wire rd_rst_busy
);	
   
assign   rd_en = ~empty;
	
always@(posedge  i_zj_clk)
begin 
    if(rd_en)begin
     	o_txrxlck_vld    <= 1'b1;
     	o_txrxlck        <= dout;
	end else begin
     	o_txrxlck_vld    <= 1'b0;	
	end 
end 
///////////zj读取接收和发送本振时钟的锁定状态end ///////////////////////////////////////////////////////////////////////	
/***********************************************************************************************************************
*
*                                   Data Analysis
*
***********************************************************************************************************************/

    AD9361Lvds2R2T AD9361Lvds2R2T
    (
        .i_clk_data                     ( i_clk_data                            ),
        .i_rst_data                     ( i_rst_data                            ),
    
        .i_clk_smp                      ( i_clk_smp                             ),
        .i_rst_smp                      ( i_rst_smp                             ),
    
        .i_rx_frame_p                   ( i_rx_frame_p                          ),
        .i_rx_frame_n                   ( i_rx_frame_n                          ),
    
        .i_rx_din_p                     ( i_rx_din_p                            ),
        .i_rx_din_n                     ( i_rx_din_n                            ),
    
        .o_ch1_rx_data_i                ( ch1_adc_i                             ),
        .o_ch1_rx_data_q                ( ch1_adc_q                             ),
    
        .o_ch2_rx_data_i                ( o_adc_i                               ),
        .o_ch2_rx_data_q                ( o_adc_q                               ),
    
        .o_fb_clk_p                     ( o_fb_clk_p                            ),
        .o_fb_clk_n                     ( o_fb_clk_n                            ),
    
        .o_tx_frame_p                   ( o_tx_frame_p                          ),
        .o_tx_frame_n                   ( o_tx_frame_n                          ),
    
        .i_ch1_tx_data_i                ( dac_i                                 ),
        .i_ch1_tx_data_q                ( dac_q                                 ),
                                                                  
        .i_ch2_tx_data_i                ( dac_i                                 ),
        .i_ch2_tx_data_q                ( dac_q                                 ),
    
        .o_tx_dout_p                    ( o_tx_dout_p                           ),
        .o_tx_dout_n                    ( o_tx_dout_n                           )
    );

/***********************************************************************************************************************
*
*                                       TX Type Select
*
***********************************************************************************************************************/
    
                            
(*mark_debug="true"*)    reg             [7  : 0]            s_tx_type                               ;
    
    AD9361TxTypeCtrl AD9361TxTypeCtrl
    (
        .i_clk                          ( i_clk_smp                             ),
        .i_rst                          ( i_rst_smp                             ),

        .i_tx_type                      ( s_tx_type                             ),//vio_tx_type                           ),

        .i_tone_fcw                     ( vio_tx_tone_fcw                       ),

        .i_dac_i                        ( i_dac_i                               ),
        .i_dac_q                        ( i_dac_q                               ),

        .o_dac_i                        ( dac_i                                 ),
        .o_dac_q                        ( dac_q                                 )
    );

/***********************************************************************************************************************
*
*                                       RX/TX Enable
*
***********************************************************************************************************************/

    assign o_tx_ch_en = vio_rtx_ctrl ? vio_tx_en : i_tx_en;
    assign o_rx_ch_en = vio_rtx_ctrl ? vio_rx_en : i_rx_en;
	
/////////////////////发送源控制
//        input                                     i_src_en                      ,                 
 //       input    [7:0]                            i_src                         ,	//0：正常信号源1：单音信号源 2：qpsk信号源		
///////////////////////////////////	
(*mark_debug="true"*)wire              src_rden    ;
(*mark_debug="true"*)wire[7:0]         src_dout    ;
wire              src_full    ;
(*mark_debug="true"*)wire              src_empty   ;
fifo_ADCSRC fifo_ADCSRC_inst (
  .rst    (    1'b0        ),        // input wire rst
  .wr_clk (    i_zj_clk    ),        // input wire wr_clk
  .rd_clk (    i_clk_smp   ),        // input wire rd_clk
  .din    (    i_src       ),        // input wire [7 : 0] din
  .wr_en  (    i_src_en    ),        // input wire wr_en
  .rd_en  (    src_rden    ),        // input wire rd_en
  .dout   (    src_dout    ),        // output wire [7 : 0] dout
  .full   (    src_full    ),        // output wire full
  .empty  (    src_empty   )         // output wire empty
);	
	
assign  src_rden = ~src_empty;
	
always@(posedge i_clk_smp)	
begin 
    if(i_rst_smp)
	    s_tx_type  <= 0;
	else if(src_rden)
	    s_tx_type  <= src_dout;
	else if(vio_spi_ctrl)
	    s_tx_type  <= vio_tx_type;
	else 
	    s_tx_type  <= s_tx_type;
end 


endmodule
