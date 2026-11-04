`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2022/12/28 14:55:52
// Design Name: 
// Module Name: Hop_Freq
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


module Hop_Freq(

	input                                 i_clk_cfg            ,
	input                                 i_rst_cfg            ,
	
(*mark_debug="true"*)	input  [11:0]     TrFreqData           ,
(*mark_debug="true"*)	input             TrFreqDValid_t       ,
(*mark_debug="true"*)	input             TrFreqDValid_r       ,
(*mark_debug="true"*)   output            TrFreqData_cfg_end   ,
	
	input                                 ad9361_cfg_done      ,
	input                                 ad9361_spi_rdy       ,
	// input  [7:0]                          spi_rdata            ,
(*mark_debug="true"*)	output reg[23:0]  spi_wdata            ,
(*mark_debug="true"*)	output reg        spi_wdata_valid      

    );
	
	
	
wire [23:0]              rf_f1         ;
wire [23:0]              rf_f2         ;
wire [23:0]              rf_f3         ;
wire [23:0]              rf_f4         ;
wire [23:0]              rf_f5         ;
wire [31:0]              rf_ferq_in    ;
wire [23:0]              rf_n_5        ;
wire [23:0]              Vco_6         ;
wire                     ferq_value_in ;
(*mark_debug="true"*)wire                     rf_para_value ;	
	
	
reg  	          Freq_updata_r3  ;
reg  	          Freq_updata_r0  ;	
reg  	          Freq_updata_r1  ;	
reg  	          Freq_updata_r2  ;
	
	
wire    [11:0]	  addra    ; 
reg     [11:0]	  addrb    ; 	
reg               wea=0    ;
reg               web      ;
reg               ena=0    ;	
reg               enb      ;	
wire    [33:0]    dina     ;
reg     [33:0]    dinb=0   ;	
wire    [33:0]    doutb    ;

assign   dina   = 34'd0;
assign   addra  = 12'd0;


(*mark_debug="true"*)	reg     i_tx_rx_scl;   // 1  tx   0 rx 
(*mark_debug="true"*)	reg     i_tx_rx_scl_start;
(*mark_debug="true"*)	reg     i_tx_rx_scl_start_end;
assign  TrFreqData_cfg_end = i_tx_rx_scl_start_end;

always@(posedge i_clk_cfg)	begin
	if(i_rst_cfg) 
        i_tx_rx_scl   <= 1'b0;
	else if(i_tx_rx_scl_start_end)
	    i_tx_rx_scl   <= 1'b0;
    else if(i_tx_rx_scl_start)
	    i_tx_rx_scl   <= 1'b1;
	else 
	    i_tx_rx_scl   <= i_tx_rx_scl;
end

always@(posedge i_clk_cfg)	begin
	if(i_rst_cfg)begin
		
		Freq_updata_r3   <=  1'd0 ;
		Freq_updata_r0  <=  1'd0 ;
		Freq_updata_r1  <=  1'd0 ;
		Freq_updata_r2  <=  1'd0 ;
	
	end
	else begin
	
		Freq_updata_r0  <=  TrFreqDValid_t||TrFreqDValid_r     ;
		Freq_updata_r1  <=  Freq_updata_r0                   ;
		Freq_updata_r2  <=  Freq_updata_r1                   ;
		Freq_updata_r3  <=  Freq_updata_r1&(!Freq_updata_r2) ;	
		
	end
end 
	
(*mark_debug="true"*)	reg  [7:0]	 state_ram  ;
	
	
always@(posedge i_clk_cfg)	begin
	if(i_rst_cfg)begin
	
		state_ram  				<= 8'd0 ;
		enb        				<= 1'd0 ;
		web        				<= 1'd0 ;
		addrb      				<= 12'd0 ;
		i_tx_rx_scl_start   	<= 1'b0;
	end
	else begin
		case(state_ram)
			8'd0:begin
				if(ad9361_cfg_done)begin
					state_ram  <= state_ram+1 ;
					enb        <= 1'd0 ;
					web        <= 1'd0 ;
					addrb      <= 12'd0 ;
				end
				else begin
					state_ram  <= state_ram   ;
					enb        <= 1'd0 ;
					web        <= 1'd0 ;
					addrb      <= 12'd0 ;
				end 
			end
			8'd1:begin
				if(Freq_updata_r3)begin
					state_ram  <= state_ram +1  ;
					enb        <= 1'd1          ;
					web        <= 1'd0          ;
					addrb      <= TrFreqData     ;	
                    if(TrFreqDValid_t)
                        i_tx_rx_scl_start  <= 1'b1;
                    else 	
                        i_tx_rx_scl_start  <= 1'b0;					
				end                             
				else begin
					state_ram  <= state_ram     ;
					enb        <= 1'd0          ;
					web        <= 1'd0          ;
					addrb      <= addrb         ;					
				end 
			end
			8'd2:begin
				state_ram  			<= state_ram+1     ;
				enb        			<= enb             ;
				web        			<= 1'd0            ;
				addrb      			<= addrb           ;	
                i_tx_rx_scl_start  	<= 1'b0    		   ;					
			end 
			8'd3:begin
				if(spi_wdata_valid)begin
					state_ram  <= 8'd1        ;
					enb        <= 1'd0        ;
					web        <= 1'd0        ;
					addrb      <= addrb       ;							
				end
				else begin
					state_ram  <= state_ram   ;
					enb        <= enb         ;
					web        <= 1'd0        ;
					addrb      <= addrb       ;							
				end 
			end
			default:begin
				state_ram          <= 8'd0 ;
				enb                <= 1'd0 ;
				web                <= 1'd0 ;
				addrb              <= 12'd0;	
                i_tx_rx_scl_start  <= 1'b0;					
			end 
		endcase
	end 
end 
	
Freq_mun_tx Freq_mun_tx (

  .clka   (    i_clk_cfg     ),      // input wire clka
  .ena    (    ena           ),      // input wire ena
  .wea    (    wea           ),      // input wire [0 : 0] wea
  .addra  (    addra         ),      // input wire [8 : 0] addra
  .dina   (    dina          ),      // input wire [15 : 0] dina
  .douta  (                  ),      // output wire [15 : 0] douta
  .clkb   (    i_clk_cfg     ),      // input wire clkb
  .enb    (    enb           ),      // input wire enb
  .web    (    web           ),      // input wire [0 : 0] web
  .addrb  (    addrb         ),      // input wire [8 : 0] addrb
  .dinb   (    dinb          ),      // input wire [15 : 0] dinb
  .doutb  (    doutb         )       // output wire [15 : 0] doutb
  
);	


(*mark_debug="true"*)	reg  [35:0] ram_freq_lo ;

always@(posedge i_clk_cfg) begin
	if(i_rst_cfg)begin
		ram_freq_lo   <=  36'd0 ;
	end
	else begin
		if(state_ram==3)begin
			if(TrFreqDValid_t)begin
				ram_freq_lo   <=  doutb ;
			end
			else begin
				if(TrFreqDValid_r)begin
					//ram_freq_lo   <=  doutb +32'd636500000;
					//ram_freq_lo   <=  doutb +36'd2_100_000_000;
					ram_freq_lo   <=  doutb ;
				end
				else begin
					ram_freq_lo   <=  ram_freq_lo ;
				end 
			end		
		end
		else begin
			ram_freq_lo   <=  ram_freq_lo ;
		end 
	end 
end 


	
(*mark_debug="true"*)	reg   ram_freq_lo_valid_r  ;
reg   ram_freq_lo_valid_r0 ;
reg   ram_freq_lo_valid_r1 ;
reg   ram_freq_lo_valid_r2 ;
reg   ram_freq_lo_valid_r3 ;
reg   ram_freq_lo_valid_r4 ;

reg   ad9361_spi_rdy_r0 ;
reg   ad9361_spi_rdy_r1 ;
reg   ad9361_spi_rdy_r2 ;
(*mark_debug="true"*)	reg   ad9361_spi_rdy_r3 ;	
	
always@(posedge i_clk_cfg)	begin
	if(i_rst_cfg)begin
		
		ram_freq_lo_valid_r  <= 1'd0  ;
		ram_freq_lo_valid_r0 <= 1'd0  ;
		ram_freq_lo_valid_r1 <= 1'd0  ;
		ram_freq_lo_valid_r2 <= 1'd0  ;
		ram_freq_lo_valid_r3 <= 1'd0  ;
		ram_freq_lo_valid_r4 <= 1'd0  ;
		
		ad9361_spi_rdy_r0    <= 1'd0 ;
		ad9361_spi_rdy_r1    <= 1'd0 ;
		ad9361_spi_rdy_r2    <= 1'd0 ;
		ad9361_spi_rdy_r3    <= 1'd0 ;
		
		
		
	
	end
	else begin
	
		ram_freq_lo_valid_r  <= ram_freq_lo_valid_r3&(!ram_freq_lo_valid_r4) ;
		ram_freq_lo_valid_r0 <= enb                                           ; 
		ram_freq_lo_valid_r1 <= ram_freq_lo_valid_r0                          ;
		ram_freq_lo_valid_r2 <= ram_freq_lo_valid_r1                          ;
		ram_freq_lo_valid_r3 <= ram_freq_lo_valid_r2                          ;
		ram_freq_lo_valid_r4 <= ram_freq_lo_valid_r3                          ;
		
		ad9361_spi_rdy_r0    <= ad9361_spi_rdy ;
		ad9361_spi_rdy_r1    <= ad9361_spi_rdy_r0 ;
		ad9361_spi_rdy_r2    <= ad9361_spi_rdy_r1 ;
		ad9361_spi_rdy_r3    <= ad9361_spi_rdy_r1&(!ad9361_spi_rdy_r2) ;		
		
		
		
		
	end 
end 	

//
////C_AD9361_FREQ_R C_AD9361_FREQ_R(
//C_AD9361_F C_AD9361_F(
//
//	.clk          ( i_clk_cfg            ),
//	.ref_clk_in   ( 32'd40000000         ),
//	.rf_f1        ( rf_f1                ),
//	.rf_f2        ( rf_f2                ),
//	.rf_f3        ( rf_f3                ),
//	.rf_f4        ( rf_f4                ),
//
//	.rf_ferq_in   ( ram_freq_lo          ),
//	.rf_n_5       ( rf_n_5               ),
//	.Vco_6        ( Vco_6                ),
//	.ferq_value_in( ram_freq_lo_valid_r  ),
//	.rf_para_value( rf_para_value        ),
//	.rst          ( i_rst_cfg            ),
//	.tx_rx_scl    ( 1'd1                 )
//
//);	


C_AD9361_F C_AD9361_F(

 
	.i_clk               (i_clk_cfg          ),
	.i_rst               (i_rst_cfg          ),
	.i_ref_clk_in        (36'd40000000       ),
	.i_rf_ferq_in        (ram_freq_lo        ),
	.i_ferq_value_in     (ram_freq_lo_valid_r),
	.i_tx_rx_scl         (i_tx_rx_scl        ),
	//.i_tx_rx_scl         (1'd1               ),
					    
	.o_rf_para_value     (rf_para_value      ),
	.o_rf_f1             (rf_f1              ),
	.o_rf_f2             (rf_f2              ),
	.o_rf_f3             (rf_f3              ),
	.o_rf_f4             (rf_f4              ),
	.o_rf_n_5            (rf_n_5             ),
	.o_Vco_6             (Vco_6              )

    );


	
(*mark_debug="true"*)reg  [7:0] state ;
	
always@(posedge i_clk_cfg)	begin
	if(i_rst_cfg)begin
		spi_wdata              <= 8'd0  ;
		spi_wdata_valid        <= 1'd0  ;
		i_tx_rx_scl_start_end  <= 1'd0  ;
		state                  <= 8'd0  ;
	end
	else begin
		case(state)
			8'd0:begin
			   i_tx_rx_scl_start_end  <= 1'b0;		
				if(ad9361_cfg_done)begin
					spi_wdata        <= 8'd0  ;
					spi_wdata_valid  <= 1'd0  ;
					state            <= state+1 ;					
				end
				else begin
					spi_wdata        <= 8'd0  ;
					spi_wdata_valid  <= 1'd0  ;
					state            <= 8'd0  ;					
				end 
			end
			8'd1:begin
				if(rf_para_value)begin
					spi_wdata        <= rf_f1    ;
					spi_wdata_valid  <= 1'd1     ;
					state            <= state+1  ;					
				end
				else begin
					spi_wdata        <= 8'd0  ;
					spi_wdata_valid  <= 1'd0  ;
					state            <= state ;					
				end 
			end
			8'd2:begin
				if(ad9361_spi_rdy_r3)begin
					spi_wdata        <= rf_f2    ;
					spi_wdata_valid  <= 1'd1     ;
					state            <= state+1  ;						
				end
				else begin
					spi_wdata        <= spi_wdata    ;
					spi_wdata_valid  <= 1'd0     ;
					state            <= state    ;						
				end 
			end
			8'd3:begin
				if(ad9361_spi_rdy_r3)begin
					spi_wdata        <= rf_f3    ;
					spi_wdata_valid  <= 1'd1     ;
					state            <= state+1  ;						
				end
				else begin
					spi_wdata        <= spi_wdata    ;
					spi_wdata_valid  <= 1'd0     ;
					state            <= state    ;						
				end 
			end 
			8'd4:begin
				if(ad9361_spi_rdy_r3)begin
					spi_wdata        <= rf_f4    ;
					spi_wdata_valid  <= 1'd1     ;
					state            <= state+1  ;						
				end
				else begin
					spi_wdata        <= spi_wdata    ;
					spi_wdata_valid  <= 1'd0     ;
					state            <= state    ;						
				end 
			end 
			8'd5:begin
				if(ad9361_spi_rdy_r3)begin
					spi_wdata        <= rf_n_5    ;
					spi_wdata_valid  <= 1'd1     ;
					state            <= state+1  ;						
				end
				else begin
					spi_wdata        <= spi_wdata    ;
					spi_wdata_valid  <= 1'd0     ;
					state            <= state    ;						
				end 
			end 
			8'd6:begin
				if(ad9361_spi_rdy_r3)begin
					//spi_wdata        <= {Vco_6[23:4],4'h1}    ;
					spi_wdata        <= {Vco_6[23:4],4'h0}    ;   //>3G
					spi_wdata_valid  <= 1'd1     ;
					state            <= state+1  ;						
				end
				else begin
					spi_wdata        <= spi_wdata    ;
					spi_wdata_valid  <= 1'd0     ;
					state            <= state    ;						
				end 
			end 
			8'd7:begin
				if(ad9361_spi_rdy_r3)begin
					spi_wdata        	  <= 0     ;
					spi_wdata_valid  	  <= 0     ;
					state            	  <= 0     ;	
                   i_tx_rx_scl_start_end  <= 1'b1  ;					
				end
				else begin
					spi_wdata             <= spi_wdata;
					spi_wdata_valid       <= 1'd0     ;
					state                 <= state    ;						
				end 			
			end 
			default:begin
				spi_wdata        <= 8'd0  ;
				spi_wdata_valid  <= 1'd0  ;
				state            <= 8'd0  ;				
			end 
		endcase
	end 
end 
	
	
endmodule
