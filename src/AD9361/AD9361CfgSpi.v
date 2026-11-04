`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2016/09/24 09:36:29
// Design Name: 
// Module Name: Ad9361_Spi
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


module AD9361CfgSpi(

    input					clk,			//40M的SPI工作时钟
    input					rst_n,			//复位信号

    output 		reg			spi_cs,			//SPI片选线
    output 		reg			spi_clk,		//SPI时钟线
    input 					spi_do,			//SPI数据输出线
    output 		reg			spi_di,			//SPI数据输入线

    input	        		en,				//
    input 		[23:0]		datain,			//
    output  	reg [7:0]  	dataout,		//
    output  	reg	        rd_wr_done,		//
    output      reg         ready
    );
	
reg rst_n_r  ;
reg rst_n_rr ;
//数据同步
always@(posedge clk)begin
    rst_n_r  <= rst_n   ;
    rst_n_rr <= rst_n_r ;
end	

reg  en_r   ;
reg  en_rr  ;
wire en_pos ;
//使能上升沿捕获
always@(posedge clk or negedge rst_n_rr)begin
    if(rst_n_rr)begin
        en_r  <= 1'b0 ;
        en_rr <= 1'b0 ;
    end 
    else begin
        en_r  <= en   ;
        en_rr <= en_r ;
    end
end		

assign	en_pos = en_r & ~en_rr;

//读写状态机
reg [7:0]   count    ;
reg [23:0]  datain_r ;
reg [2:0]   STATE    ;

parameter [2:0] IDLE = 3'd0,	S1 = 3'd1, S2 = 3'd2, S3 = 3'd3, S4 = 3'd4 ;
always@(posedge clk or negedge rst_n_rr)begin
    if(rst_n_rr)begin
        spi_cs 	   <= 1'b1  ;
        spi_clk    <= 1'b0  ;
        spi_di	   <= 1'b0  ;
        count	   <= 8'd0  ;
        rd_wr_done <= 1'b0  ;
        datain_r   <= 24'd0 ;
        STATE	   <= IDLE  ;
        ready <= 1'b0;
    end
    else case(STATE)
        IDLE: 
        begin
            if(en_pos)begin
                spi_cs   <= 1'b1   ;
                spi_clk  <= 1'b0   ;
                datain_r <= datain ;

                STATE	 <= S1;
                ready <= 1'b0;
            end
            else begin
                spi_cs     <= 1'b1 ;
                spi_clk    <= 1'b0 ;
                rd_wr_done <= 1'b0 ;
            
                STATE <= IDLE;
                ready <= 1'b1;
            end
        end
        S1:	
        begin 
            count   <= 8'd23 ; //23
            spi_cs  <= 1'b0  ;
            spi_clk <= 1'b0  ;
            spi_di  <= 1'b0  ;

            STATE	<= S2;
        end
        S2:begin
            spi_clk <= 1'b1            ;
            spi_di  <= datain_r[count] ;

            STATE <= S3 ;
        end
        S3:
        begin//通过MOSI发送24bit
            spi_clk <= 1'b0       ;
            spi_di  <= spi_di     ;
            count   <= count-1'b1 ;

            if(!count)begin//所有位已经发送完成
                count <= 8'd0 ;

                STATE <= S4 ;                
            end
            else 
            begin
                STATE <= S2 ;
            end
        end
        S4:
        begin
            spi_clk    <= 1'b0 ;
            spi_cs     <= 1'b1 ;
            spi_di     <= 1'b0 ;
            rd_wr_done <= 1'b1 ; //数据发送完成标志

            STATE <= IDLE ;
            ready <= 1'b1;
        end
        default:
        begin
            spi_clk    <= 1'b0 ;
            spi_cs     <= 1'b1 ;
            spi_di     <= 1'b0 ;
            count      <= 8'd0 ;
            rd_wr_done <= 1'b0 ;
            ready <= 1'b1;
        end
    endcase
end

//锁存读数据
wire commd;
//assign commd = datain_r[FRAM_WIDTH-1];
assign commd = datain_r[23];
 
always@(posedge clk or negedge rst_n_rr)begin
	if(rst_n_rr)
		dataout <=	8'd0;
	else if(STATE==S3 && count<8 && ~commd)
        dataout <= {dataout[6:0],spi_do};
	else 
        dataout	<=	dataout;
end	
	
	
	
	
	
	
	
	
	
	
	
	
	
	
	
	
	
	
	
	
	
	
	
	
endmodule
