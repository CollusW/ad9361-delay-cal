`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2023/04/15 16:42:38
// Design Name: 
// Module Name: C_AD9361_F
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


module C_AD9361_F(

 
	input                   i_clk            ,
	input                   i_rst            ,
	input          [35:0]   i_ref_clk_in     ,
	input          [35:0]   i_rf_ferq_in     ,
	input                   i_ferq_value_in  ,
	input                   i_tx_rx_scl      ,

(*mark_debug="true"*)	output                  o_rf_para_value  ,
(*mark_debug="true"*)	output   reg   [23:0]   o_rf_f1          ,
	output   reg   [23:0]   o_rf_f2          ,
	output   reg   [23:0]   o_rf_f3          ,
	output   reg   [23:0]   o_rf_f4          ,
	output   reg   [23:0]   o_rf_n_5         ,
(*mark_debug="true"*)	output   reg   [23:0]   o_Vco_6          

    );
	
reg  i_ferq_value_in_r0 ;

reg  i_ferq_value_in_r2 ;

	
always@(posedge i_clk)	begin
	if(i_rst)begin
	
		i_ferq_value_in_r0  <= 1'd0                                     ;
		i_ferq_value_in_r2  <= 1'd0                                     ;
		
	end
	else begin
	
		i_ferq_value_in_r0  <= i_ferq_value_in                          ;
		i_ferq_value_in_r2  <= i_ferq_value_in_r0&(!i_ferq_value_in_r2) ;	
		
	end 
end 
	
reg  [35:0] i_ref_clk_in_r ;
reg  [3:0]  Vco_r          ;

always@(posedge i_clk) begin
	if(i_rst)begin
		i_ref_clk_in_r    <=  i_ref_clk_in  ;
		Vco_r             <=  4'd0          ;
	end
	else begin
		if(i_rf_ferq_in>=36'd3000000000)begin
			i_ref_clk_in_r    <=  i_ref_clk_in  ;
			Vco_r             <=  4'd0          ;
		end
		else if((i_rf_ferq_in>=36'd1500000000)&&(i_rf_ferq_in<36'd3000000000))  begin
			i_ref_clk_in_r    <=  {1'b0,i_ref_clk_in[35:1]}  ;
			Vco_r             <=  4'd1          ;
		end
		else  if((i_rf_ferq_in>=36'd700000000)&&(i_rf_ferq_in<36'd1500000000))  begin
			i_ref_clk_in_r    <=  {2'b0,i_ref_clk_in[35:2]}  ;
			Vco_r             <=  4'd2          ;
		end
		else if((i_rf_ferq_in>=36'd375000000)&&(i_rf_ferq_in<36'd700000000))  begin
			i_ref_clk_in_r    <=  {3'b0,i_ref_clk_in[35:3]}  ;
			Vco_r             <=  4'd3          ;
		end
		else  if((i_rf_ferq_in>=36'd187500000)&&(i_rf_ferq_in<36'd375000000))  begin
			i_ref_clk_in_r    <=  {4'b0,i_ref_clk_in[35:4]}  ;
			Vco_r             <=  4'd4          ;
		end
		else  if((i_rf_ferq_in>=36'd193750000)&&(i_rf_ferq_in<36'd187500000))  begin
			i_ref_clk_in_r    <=  {5'b0,i_ref_clk_in[35:5]}  ;
			Vco_r             <=  4'd5          ;
		end	
		else begin
			i_ref_clk_in_r    <=  {6'b0,i_ref_clk_in[35:6]}  ;
			Vco_r             <=  4'd6          ;
		end
	end 
end 
	
wire             m_axis_dout_tvalid     ;
wire    [71 : 0] m_axis_dout_tdata	    ;

wire    [35:0]   m_axis_dout_tdata_N    ;
wire    [35:0]   m_axis_dout_tdata_F    ;	

reg              m_axis_dout_tvalid_r0  ;
reg              m_axis_dout_tvalid_r1  ;
reg              m_axis_dout_tvalid_r2  ;

DIV_RFPLL_VCO_CALCA DIV_RFPLL_VCO_CALCA (
  .aclk                    ( i_clk                  ),                                      // input wire aclk
  .aresetn                 ( !i_rst                 ),                                // input wire aresetn
  .s_axis_divisor_tvalid   ( i_ferq_value_in_r2     ),    // input wire s_axis_divisor_tvalid
  .s_axis_divisor_tdata    ( {4'd0,i_ref_clk_in_r}  ),      // input wire [39 : 0] s_axis_divisor_tdata
  .s_axis_dividend_tvalid  ( i_ferq_value_in_r2     ),  // input wire s_axis_dividend_tvalid
  .s_axis_dividend_tdata   ( {4'd0,i_rf_ferq_in}    ),    // input wire [39 : 0] s_axis_dividend_tdata
  .m_axis_dout_tvalid      ( m_axis_dout_tvalid     ),          // output wire m_axis_dout_tvalid
  .m_axis_dout_tdata       ( m_axis_dout_tdata      )            // output wire [71 : 0] m_axis_dout_tdata
);	
	
	
always@(posedge i_clk)	begin
	if(i_rst)begin
	
		m_axis_dout_tvalid_r0 <= 1'd0 ;
		m_axis_dout_tvalid_r1 <= 1'd0 ;
		m_axis_dout_tvalid_r2 <= 1'd0 ;
		
	end
	else begin
	
		m_axis_dout_tvalid_r0 <= m_axis_dout_tvalid;
		m_axis_dout_tvalid_r1 <= m_axis_dout_tvalid_r0 ;
		m_axis_dout_tvalid_r2 <= m_axis_dout_tvalid_r0&(!m_axis_dout_tvalid_r1) ;
				
	end 
end 
	
	
assign  m_axis_dout_tdata_N	  =   m_axis_dout_tdata[71:36] ;////整数部分
assign  m_axis_dout_tdata_F	  =   m_axis_dout_tdata[35:0 ] ;////小数部分
	
wire   	 [71 : 0] m_axis_dout_tdata_P  ;
	
mult_gen_P mult_gen_P (

  .CLK (i_clk               ),  // input wire CLK
  .A   (36'd8388593         ),      // input wire [35 : 0] A
  .B   (m_axis_dout_tdata_F ),      // input wire [35 : 0] B
  .P   (m_axis_dout_tdata_P)      // output wire [71 : 0] P
);	
	
wire   [35:0]   P_F  ;	
	
assign  	P_F   = m_axis_dout_tdata_P[71:36] + m_axis_dout_tdata_P[35]  ;  ////四舍五入




always@(posedge i_clk)begin
	if(i_rst)begin
	
		o_rf_f1      <= 24'h0 ;
		o_rf_f2      <= 24'h0 ;
		o_rf_f3      <= 24'h0 ;
		o_rf_f4      <= 24'h0 ;
		o_rf_n_5     <= 24'h0 ;
		o_Vco_6      <= 24'h0 ;
	
	end
	else begin
		if(i_tx_rx_scl)begin   //tx
			o_rf_f1      <= {16'h8273,P_F[7 :0 ] }  ;
			o_rf_f2      <= {16'h8274,P_F[15:8 ] }  ;
			o_rf_f3      <= {16'h8275,P_F[23:16] }  ;
			o_rf_f4      <= {16'h8272,m_axis_dout_tdata_N[15:8]}  ;
			o_rf_n_5     <= {16'h8271,m_axis_dout_tdata_N[7:0 ]}  ;
			o_Vco_6      <= {16'h8005,Vco_r ,4'b0}  ;			
		end
		else begin//rx
			o_rf_f1      <= {16'h8233,P_F[7 :0 ] }  ;
			o_rf_f2      <= {16'h8234,P_F[15:8 ] }  ;
			o_rf_f3      <= {16'h8235,P_F[23:16] }  ;
			o_rf_f4      <= {16'h8232,m_axis_dout_tdata_N[15:8]}  ;
			o_rf_n_5     <= {16'h8231,m_axis_dout_tdata_N[7:0 ]}  ;
			o_Vco_6      <= {16'h8005,4'b0,Vco_r}  ;			
		end 
	end 
end 


assign   o_rf_para_value  =   m_axis_dout_tvalid_r2  ;

endmodule
