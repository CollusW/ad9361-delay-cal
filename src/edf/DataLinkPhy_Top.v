// Copyright 1986-2018 Xilinx, Inc. All Rights Reserved.
// --------------------------------------------------------------------------------
// Tool Version: Vivado v.2018.3 (win64) Build 2405991 Thu Dec  6 23:38:27 MST 2018
// Date        : Sat Nov 25 14:41:05 2023
// Host        : DESKTOP-DC01MRE running 64-bit major release  (build 9200)
// Command     : write_verilog -mode synth_stub F:/ry/standard/test_match/datalinkphy_v3_3inter_edf/edf/DataLinkPhy_Top.v
// Design      : DataLinkPhy_Top
// Purpose     : Stub declaration of top-level module interface
// Device      : xc7z020clg484-1
// --------------------------------------------------------------------------------

// This empty module with port declaration file causes synthesis tools to infer a black box for IP.
// The synthesis directives are for Synopsys Synplify support to prevent IO buffer insertion.
// Please paste the declaration into a Verilog source file or add the file as an additional source.
module DataLinkPhy_Top(Ad_rst, user_rst, Ad9361_pd_clk, o_dac_i, 
  o_dac_q, i_adc_i, i_adc_q, i_user_clk, i_tx_en, i_tx_data, o_rx_en, o_rx_data, o_rx_start, 
  i_tx_start, o_tx_end, o_status, o_preamble_valid, o_preambe_value, o_agc_ctrl, o_agc_enable, 
  o_rssi, i_scramble)
/* synthesis syn_black_box black_box_pad_pin="Ad_rst,user_rst,Ad9361_pd_clk,o_dac_i[15:0],o_dac_q[15:0],i_adc_i[15:0],i_adc_q[15:0],i_user_clk,i_tx_en,i_tx_data[7:0],o_rx_en,o_rx_data[7:0],o_rx_start,i_tx_start,o_tx_end,o_status[1:0],o_preamble_valid,o_preambe_value[31:0],o_agc_ctrl[5:0],o_agc_enable,o_rssi[7:0],i_scramble[23:0]" */;
  input Ad_rst;
  input user_rst;
  input Ad9361_pd_clk;
  output [15:0]o_dac_i;
  output [15:0]o_dac_q;
  input [15:0]i_adc_i;
  input [15:0]i_adc_q;
  input i_user_clk;
  input i_tx_en;
  input [7:0]i_tx_data;
  output o_rx_en;
  output [7:0]o_rx_data;
  output o_rx_start;
  input i_tx_start;
  output o_tx_end;
  output [1:0]o_status;
  output o_preamble_valid;
  output [31:0]o_preambe_value;
  output [5:0]o_agc_ctrl;
  output o_agc_enable;
  output [7:0]o_rssi;
  input [23:0]i_scramble;
endmodule
