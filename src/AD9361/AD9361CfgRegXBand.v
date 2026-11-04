`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2015/10/14 14:21:33
// Design Name: 
// Module Name: Config_spi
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

module AD9361CfgRegXBand
(
    input	    CLK        , // in 工作时钟，当前为40M
    input	    SRST       , // in 复位信号
    output	    SPI_CSN    , // out SPI片选信号
    output	    SPI_SCLK   , // out SPI时钟信号
    output 	    SPI_SDIN   , // out SPI的MOSI
    input           SPI_SDOUT  , // in SPI的MISO
    output reg      CONFG_DONE , // out AD9364配置完成标志

    input   [23:0]  VIO_SPI_DATA , // in[23:0] 用VIO控制的配置AD9364的值
    input           VIO_SPI_EN   , // in 配置使能
    output [7:0]    SPI_DQ       , // out[7:0] 读到的AD9364芯片的配置寄存器的值
    output          SPI_DQ_EN    ,
    output          SPI_RDY      ,
    output   reg   RESETn
);
// begin =======存入AD9364的寄存器配置的ROM============================
reg     [11:0]  rom_addr      ; // 读用于存储AD9364配置寄存器值的ROM的地址
wire    [23:0]  rom_dq        ; // AD9364配置寄存器的值
// RamCfg9364 U_RamCfg9364Master  
// (
  // .clka  ( CLK           ) , // input  clka
  // .addra ( rom_addr      ) , // input  [11 : 0] addra
  // .douta ( rom_dq        )   // output [23 : 0] douta
// ) ;
AD9361_INIT_ROM_X AD9361_INIT_ROM_X (

  .clka(CLK), 			// input 			clka
  .addra(rom_addr), 	// input  [11 : 0] 	addra
  .douta(rom_dq) 		// output [23 : 0] 	douta
);
//end =======存入AD9364的寄存器配置的ROM============================

//等待20ms			
reg [19:0]	cnt_20ms  ;
reg             done_20ms ;
reg             wait_20ms ;

//等待1ms
reg [15:0]  cnt_1ms  ;
reg         done_1ms ;
reg         wait_1ms ;

//等待200ms			
reg [23:0]  cnt_200ms  ;
reg         done_200ms ;
reg         wait_200ms ;

//SPI驱动模块的接口信号
reg [23:0]  spi_data ;
reg         spi_en   ;
//wire        SPI_DQ_EN  ;

//begin =========完成AD9364的配置=================
//状态机状态定义
parameter   
    s_idle              = 4'd0 ,
    s_rd_rom            = 4'd1 ,
    s_wr_spi            = 4'd2 ,
    s_wait_spi_rdy      = 4'd3 ,
    s_wait_rom_data_rdy = 4'd4 ,
    s_wait_20ms         = 4'd5 ,
    s_wait_200ms        = 4'd6 ,
    s_wait_1ms          = 4'd7 ,
    s_cfg_done          = 4'd8 ,
    s_recfg             = 4'd9 ;

reg [3:0]   state_cur;
always  @(posedge CLK)begin
    if(SRST)begin
        rom_addr <= 12'd0 ;
        spi_en   <= 1'b0  ;
        spi_data <= 24'd0 ;

        //计时器控制
        wait_1ms   <= 1'b0 ;
        wait_20ms  <= 1'b0 ;
        wait_200ms <= 1'b0 ;

        //配置完成标志
        CONFG_DONE <= 1'b0 ;

        state_cur <= s_idle ;
        
        RESETn <= 1'b0;
    end
    else begin
        case(state_cur)
            s_idle:begin
                rom_addr <= 12'd0  ;
                spi_en   <= 1'b0   ;
                spi_data <= rom_dq ;

                //计时器控制
                wait_1ms   <= 1'b0 ;
                wait_20ms  <= 1'b0 ;
                wait_200ms <= 1'b0 ;

                CONFG_DONE <= 1'b0 ;

                state_cur <= s_rd_rom ;
                RESETn <= 1'b1;
            end
            s_rd_rom:begin
                spi_data <= rom_dq ; // 将数据发送给SPI模块
                spi_en   <= 1'b1   ; // 使能SPI写数据

                state_cur <= s_wait_spi_rdy ;
            end
            s_wait_spi_rdy:begin
                spi_en <= 1'b0 ; // 与s_rd_rom配合产生spi_en脉冲信号

                if(SPI_DQ_EN)begin // 等待SPI发送完成
                    case(rom_addr)

                        // 12'd24, 12'd2515:begin
                            // state_cur <= s_wait_1ms ;
                            // spi_data  <= 24'd0      ;
                            // wait_1ms  <= 1'b1       ;
                        // end      
                        // 12'd8, 12'd1620, 12'd1621, 12'd1622, 12'd2456, 12'd2462, 12'd2557:
                        // begin 
                            // state_cur <= s_wait_20ms ;
                            // spi_data  <= 24'd0       ;
                            // wait_20ms <= 1'b1        ;
                        // end       
                        // 12'd2522, 12'd2534:begin
                            // state_cur  <= s_wait_200ms ;
                            // spi_data   <= 24'd0        ;
                            // wait_200ms <= 1'b1         ;
                        // end

                        // 12'd2558:begin
                            // state_cur <= s_cfg_done ;
                            // spi_data  <= 24'h0      ;
                        // end
                        // default:begin
                            // state_cur <= s_wait_rom_data_rdy;
                        // end
                        // 12'd21, 12'd1618,12'd1619:begin
                            // state_cur <= s_wait_1ms ;
                            // spi_data  <= 24'd0      ;
                            // wait_1ms  <= 1'b1       ;
                        // end      
                        // 12'd1617,12'd2448,12'd2442,12'd2501,12'd2508,12'd2520:
                        // begin 
                            // state_cur <= s_wait_20ms ;
                            // spi_data  <= 24'd0       ;
                            // wait_20ms <= 1'b1        ;
                        // end       
                         
                        //AGC
						//12'd5,12'd21,12'd852,12'd853,12'd854,12'd1686,12'd1692,12'd1745,12'd1752,12'd1764:
						//12'd5,12'd42,12'd873,12'd874,12'd875,12'd1707,12'd1713,12'd1766,12'd1773,12'd1785:
						
						////MGC
						////12'd5,12'd21,12'd852,12'd853,12'd854,12'd1675,12'd1681,12'd1734,12'd1741,12'd1753:
						//12'd5,12'd42,12'd873,12'd874,12'd875,12'd1696,12'd1702,12'd1755,12'd1762,12'd1774:
								//314  AGC
						//	12'd5,12'd21,12'd852,12'd853,12'd854,12'd1686,12'd1692,12'd1745,12'd1752,12'd1764:
						12'd5,12'd21,12'd852,12'd853,12'd854,12'd1686,12'd1692,12'd1745,12'd1752,12'd1764:
						
						begin
                            state_cur  <= s_wait_200ms ;
                            spi_data   <= 24'd0        ;
                            wait_200ms <= 1'b1         ;
                        end

                        12'd2559:begin
                            state_cur <= s_cfg_done ;
                            spi_data  <= 24'h0      ;
                        end
                        default:begin
                            state_cur <= s_wait_rom_data_rdy;
                        end
                    endcase

                    rom_addr <= rom_addr + 1'b1 ;//ROM地址自增

                end
                else begin
                    state_cur <= state_cur ;

                    spi_data <= spi_data ;
                    rom_addr <= rom_addr ;
                end
            end
            s_wait_rom_data_rdy:begin
                state_cur <= s_rd_rom;
            end

            //----------------等待配置生效----------------
            s_wait_20ms:begin       
                if(done_20ms)begin
                    wait_20ms <= 1'b0      ;
                    state_cur <=  s_wait_rom_data_rdy;
                end     
                else begin
                    wait_20ms <= 1'b1;

                    state_cur <= state_cur;
                end
            end         
            s_wait_1ms:begin       
                if(done_1ms)begin
                    wait_1ms  <= 1'b0 ;

                    state_cur <= s_wait_rom_data_rdy;
                end     
                else  begin
                    wait_1ms <= 1'b1;

                    state_cur <= state_cur ;
                end
            end         
            s_wait_200ms:begin       
                if(done_200ms)begin
                    wait_200ms <= 1'b0 ;

                    state_cur  <= s_wait_rom_data_rdy;
                end     
                else  begin
                    wait_200ms <= 1'b1 ;

                    state_cur <= state_cur ;
                end
            end         
            s_cfg_done:begin
                CONFG_DONE <= 1'b1;

                if(VIO_SPI_EN)begin
                    state_cur <= s_recfg ;

                    spi_en   <= 1'b1         ;
                    spi_data <= VIO_SPI_DATA ;
                end
                else begin
                    state_cur <= state_cur;

                    spi_en   <= 1'b0     ;
                    spi_data <= spi_data ;
                end
            end
            s_recfg:begin
                spi_en   <= 1'b0     ;
                spi_data <= spi_data ;

                if(SPI_DQ_EN)begin
                    state_cur <= s_cfg_done;
                end
                else begin
                    state_cur <= state_cur;
                end
            end
            default:begin
                state_cur <= s_idle;
            end
        endcase
    end
end
//end =========完成AD9364的配置=================

//begin ===========20ms计时器==================
always @(posedge CLK)begin
    if (SRST) begin
        cnt_20ms  <= 20'd0 ;
        done_20ms <= 1'b0  ;
    end
    else if(wait_20ms)begin
        cnt_20ms <= cnt_20ms + 1'b1 ;

        if(cnt_20ms==20'd800000) 
            done_20ms <= 1'b1 ;
        else 
            done_20ms <= 1'b0 ;
    end
    else begin
        cnt_20ms  <= 20'd0 ;
        done_20ms <= 1'b0  ;
    end
end
//end ===========20ms计时器==================

//begin ===========200ms计时器==================
always @(posedge CLK)begin
    if (SRST) begin
        cnt_200ms <= 24'd0 ;
    end
    else if(wait_200ms)begin
        cnt_200ms <= cnt_200ms+ 1'b1 ;

        if(cnt_200ms==24'd10000000) 
            done_200ms <= 1'b1 ;
        else 
            done_200ms <= 1'b0 ;
    end
    else begin
            cnt_200ms  <= 24'd0 ;
            done_200ms <= 1'b0  ;
    end
end
//end ===========200ms计时器==================

//begin ===========1ms计时器==================
always @(posedge CLK)begin
    if (SRST) begin
        cnt_1ms  <= 16'd0 ;
        done_1ms <= 1'b0  ;
    end
    else if(wait_1ms)begin
        cnt_1ms <= cnt_1ms + 1'b1 ;

        if(cnt_1ms==16'd60000)  //10ms
            done_1ms <= 1'b1 ;
        else 
            done_1ms <= 1'b0 ;
    end
    else begin
        cnt_1ms  <= 16'd0 ;
        done_1ms <= 1'b0  ;
    end
end
//end ===========1ms计时器==================

//wire [7:0] dataout;
//spi配置寄存器
AD9361CfgSpi AD9361CfgSpi 
(
    .clk        ( CLK        ) ,
    .rst_n      ( SRST      ) ,
    .spi_cs     ( SPI_CSN    ) ,
    .spi_clk    ( SPI_SCLK   ) ,
    .spi_do     ( SPI_SDOUT  ) ,
    .spi_di     ( SPI_SDIN   ) ,
    .en         ( spi_en     ) ,
    .datain     ( spi_data   ) ,
    .dataout    ( SPI_DQ     ) ,
    .rd_wr_done ( SPI_DQ_EN    ),
    .ready      ( SPI_RDY    )
) ;

//assign DEBUG_REG[11:0]  = rom_addr   ;
//assign DEBUG_REG[35:12] = rom_dq     ;
//assign DEBUG_REG[39:36] = state_cur  ;
//assign DEBUG_REG[63:40] = spi_data   ;
//assign DEBUG_REG[64]    = spi_en     ;
//assign DEBUG_REG[65]    = CONFG_DONE ;

//`ifdef _DEBUG_
//    integer fid;
//    initial begin
//        fid = $fopen("./Doc/CfgAd9364.txt");
//    end
//
//    always @(posedge CLK)begin
//        if(spi_en)begin
//            $fdisplay(fid,"%h,", spi_data);
//        end
//
//        if(rom_addr==12'd2565)
//            $stop;
//    end
//
//`endif
endmodule
