// Copyright 1986-2021 Xilinx, Inc. All Rights Reserved.
// --------------------------------------------------------------------------------
// Tool Version: Vivado v.2021.1 (win64) Build 3247384 Thu Jun 10 19:36:33 MDT 2021
// Date        : Tue Mar 19 10:58:50 2024
// Host        : DESKTOP-YECHEN running 64-bit major release  (build 9200)
// Command     : write_verilog -mode synth_stub C:/Users/yechen/Desktop/lmx2594/top.v
// Design      : lmx2594_top
// Purpose     : Stub declaration of top-level module interface
// Device      : xc7k325tffg676-2
// --------------------------------------------------------------------------------

// This empty module with port declaration file causes synthesis tools to infer a black box for IP.
// The synthesis directives are for Synopsys Synplify support to prevent IO buffer insertion.
// Please paste the declaration into a Verilog source file or add the file as an additional source.
module lmx2594_top(sys_clk, rst_n, lmx2594_sen, lmx2594_sck, 
  lmx2594_sdi, lmx2594_ld, tr_en, LD_DELAY, freq_value, freq_valid)
/* synthesis syn_black_box black_box_pad_pin="sys_clk,rst_n,lmx2594_sen,lmx2594_sck,lmx2594_sdi,lmx2594_ld,tr_en,LD_DELAY[31:0],freq_value[15:0],freq_valid" */;
  input sys_clk;
  input rst_n;
  output lmx2594_sen;
  output lmx2594_sck;
  output lmx2594_sdi;
  input lmx2594_ld;
  input tr_en;
  input [31:0]LD_DELAY;
  input [15:0]freq_value;
  input freq_valid;
endmodule
