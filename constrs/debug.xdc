




create_debug_core u_ila_0 ila
set_property ALL_PROBE_SAME_MU true [get_debug_cores u_ila_0]
set_property ALL_PROBE_SAME_MU_CNT 1 [get_debug_cores u_ila_0]
set_property C_ADV_TRIGGER false [get_debug_cores u_ila_0]
set_property C_DATA_DEPTH 2048 [get_debug_cores u_ila_0]
set_property C_EN_STRG_QUAL false [get_debug_cores u_ila_0]
set_property C_INPUT_PIPE_STAGES 0 [get_debug_cores u_ila_0]
set_property C_TRIGIN_EN false [get_debug_cores u_ila_0]
set_property C_TRIGOUT_EN false [get_debug_cores u_ila_0]
set_property port_width 1 [get_debug_ports u_ila_0/clk]
connect_debug_port u_ila_0/clk [get_nets [list ClockGen/ClockGenX/inst/clk_out3]]
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe0]
set_property port_width 8 [get_debug_ports u_ila_0/probe0]
connect_debug_port u_ila_0/probe0 [get_nets [list {frame_top_inst/user_wr_data[0]} {frame_top_inst/user_wr_data[1]} {frame_top_inst/user_wr_data[2]} {frame_top_inst/user_wr_data[3]} {frame_top_inst/user_wr_data[4]} {frame_top_inst/user_wr_data[5]} {frame_top_inst/user_wr_data[6]} {frame_top_inst/user_wr_data[7]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe1]
set_property port_width 8 [get_debug_ports u_ila_0/probe1]
connect_debug_port u_ila_0/probe1 [get_nets [list {frame_top_inst/user_rd_data[0]} {frame_top_inst/user_rd_data[1]} {frame_top_inst/user_rd_data[2]} {frame_top_inst/user_rd_data[3]} {frame_top_inst/user_rd_data[4]} {frame_top_inst/user_rd_data[5]} {frame_top_inst/user_rd_data[6]} {frame_top_inst/user_rd_data[7]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe2]
set_property port_width 32 [get_debug_ports u_ila_0/probe2]
connect_debug_port u_ila_0/probe2 [get_nets [list {slave_tx_cnt[0]} {slave_tx_cnt[1]} {slave_tx_cnt[2]} {slave_tx_cnt[3]} {slave_tx_cnt[4]} {slave_tx_cnt[5]} {slave_tx_cnt[6]} {slave_tx_cnt[7]} {slave_tx_cnt[8]} {slave_tx_cnt[9]} {slave_tx_cnt[10]} {slave_tx_cnt[11]} {slave_tx_cnt[12]} {slave_tx_cnt[13]} {slave_tx_cnt[14]} {slave_tx_cnt[15]} {slave_tx_cnt[16]} {slave_tx_cnt[17]} {slave_tx_cnt[18]} {slave_tx_cnt[19]} {slave_tx_cnt[20]} {slave_tx_cnt[21]} {slave_tx_cnt[22]} {slave_tx_cnt[23]} {slave_tx_cnt[24]} {slave_tx_cnt[25]} {slave_tx_cnt[26]} {slave_tx_cnt[27]} {slave_tx_cnt[28]} {slave_tx_cnt[29]} {slave_tx_cnt[30]} {slave_tx_cnt[31]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe3]
set_property port_width 32 [get_debug_ports u_ila_0/probe3]
connect_debug_port u_ila_0/probe3 [get_nets [list {slave_rx_cnt[0]} {slave_rx_cnt[1]} {slave_rx_cnt[2]} {slave_rx_cnt[3]} {slave_rx_cnt[4]} {slave_rx_cnt[5]} {slave_rx_cnt[6]} {slave_rx_cnt[7]} {slave_rx_cnt[8]} {slave_rx_cnt[9]} {slave_rx_cnt[10]} {slave_rx_cnt[11]} {slave_rx_cnt[12]} {slave_rx_cnt[13]} {slave_rx_cnt[14]} {slave_rx_cnt[15]} {slave_rx_cnt[16]} {slave_rx_cnt[17]} {slave_rx_cnt[18]} {slave_rx_cnt[19]} {slave_rx_cnt[20]} {slave_rx_cnt[21]} {slave_rx_cnt[22]} {slave_rx_cnt[23]} {slave_rx_cnt[24]} {slave_rx_cnt[25]} {slave_rx_cnt[26]} {slave_rx_cnt[27]} {slave_rx_cnt[28]} {slave_rx_cnt[29]} {slave_rx_cnt[30]} {slave_rx_cnt[31]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe4]
set_property port_width 8 [get_debug_ports u_ila_0/probe4]
connect_debug_port u_ila_0/probe4 [get_nets [list {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/cmd_type[0]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/cmd_type[1]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/cmd_type[2]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/cmd_type[3]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/cmd_type[4]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/cmd_type[5]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/cmd_type[6]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/cmd_type[7]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe5]
set_property port_width 4 [get_debug_ports u_ila_0/probe5]
connect_debug_port u_ila_0/probe5 [get_nets [list {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/state[0]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/state[1]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/state[2]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/state[3]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe6]
set_property port_width 16 [get_debug_ports u_ila_0/probe6]
connect_debug_port u_ila_0/probe6 [get_nets [list {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[0]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[1]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[2]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[3]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[4]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[5]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[6]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[7]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[8]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[9]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[10]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[11]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[12]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[13]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[14]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/frame_cnt[15]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe7]
set_property port_width 16 [get_debug_ports u_ila_0/probe7]
connect_debug_port u_ila_0/probe7 [get_nets [list {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[0]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[1]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[2]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[3]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[4]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[5]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[6]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[7]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[8]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[9]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[10]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[11]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[12]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[13]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[14]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error_cnt[15]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe8]
set_property port_width 4 [get_debug_ports u_ila_0/probe8]
connect_debug_port u_ila_0/probe8 [get_nets [list {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait0_cnt[0]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait0_cnt[1]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait0_cnt[2]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait0_cnt[3]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe9]
set_property port_width 8 [get_debug_ports u_ila_0/probe9]
connect_debug_port u_ila_0/probe9 [get_nets [list {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_din[0]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_din[1]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_din[2]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_din[3]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_din[4]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_din[5]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_din[6]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_din[7]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe10]
set_property port_width 8 [get_debug_ports u_ila_0/probe10]
connect_debug_port u_ila_0/probe10 [get_nets [list {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/buffer_din[0]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/buffer_din[1]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/buffer_din[2]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/buffer_din[3]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/buffer_din[4]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/buffer_din[5]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/buffer_din[6]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/buffer_din[7]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe11]
set_property port_width 8 [get_debug_ports u_ila_0/probe11]
connect_debug_port u_ila_0/probe11 [get_nets [list {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout0[0]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout0[1]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout0[2]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout0[3]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout0[4]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout0[5]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout0[6]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout0[7]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe12]
set_property port_width 8 [get_debug_ports u_ila_0/probe12]
connect_debug_port u_ila_0/probe12 [get_nets [list {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout[0]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout[1]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout[2]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout[3]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout[4]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout[5]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout[6]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout[7]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe13]
set_property port_width 16 [get_debug_ports u_ila_0/probe13]
connect_debug_port u_ila_0/probe13 [get_nets [list {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[0]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[1]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[2]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[3]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[4]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[5]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[6]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[7]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[8]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[9]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[10]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[11]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[12]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[13]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[14]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fram_size[15]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe14]
set_property port_width 8 [get_debug_ports u_ila_0/probe14]
connect_debug_port u_ila_0/probe14 [get_nets [list {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout1[0]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout1[1]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout1[2]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout1[3]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout1[4]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout1[5]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout1[6]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_dout1[7]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe15]
set_property port_width 8 [get_debug_ports u_ila_0/probe15]
connect_debug_port u_ila_0/probe15 [get_nets [list {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/crc_lock[0]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/crc_lock[1]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/crc_lock[2]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/crc_lock[3]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/crc_lock[4]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/crc_lock[5]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/crc_lock[6]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/crc_lock[7]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe16]
set_property port_width 8 [get_debug_ports u_ila_0/probe16]
connect_debug_port u_ila_0/probe16 [get_nets [list {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_passdata[0]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_passdata[1]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_passdata[2]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_passdata[3]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_passdata[4]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_passdata[5]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_passdata[6]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_passdata[7]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe17]
set_property port_width 3 [get_debug_ports u_ila_0/probe17]
connect_debug_port u_ila_0/probe17 [get_nets [list {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wrht_cnt[0]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wrht_cnt[1]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wrht_cnt[2]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe18]
set_property port_width 32 [get_debug_ports u_ila_0/probe18]
connect_debug_port u_ila_0/probe18 [get_nets [list {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[0]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[1]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[2]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[3]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[4]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[5]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[6]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[7]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[8]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[9]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[10]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[11]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[12]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[13]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[14]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[15]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[16]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[17]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[18]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[19]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[20]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[21]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[22]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[23]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[24]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[25]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[26]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[27]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[28]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[29]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[30]} {frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/wait_time2[31]}]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe19]
set_property port_width 1 [get_debug_ports u_ila_0/probe19]
connect_debug_port u_ila_0/probe19 [get_nets [list frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/buffer_empty]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe20]
set_property port_width 1 [get_debug_ports u_ila_0/probe20]
connect_debug_port u_ila_0/probe20 [get_nets [list frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/buffer_full]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe21]
set_property port_width 1 [get_debug_ports u_ila_0/probe21]
connect_debug_port u_ila_0/probe21 [get_nets [list frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/buffer_rst]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe22]
set_property port_width 1 [get_debug_ports u_ila_0/probe22]
connect_debug_port u_ila_0/probe22 [get_nets [list frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/buffer_wr_en]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe23]
set_property port_width 1 [get_debug_ports u_ila_0/probe23]
connect_debug_port u_ila_0/probe23 [get_nets [list frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_empty]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe24]
set_property port_width 1 [get_debug_ports u_ila_0/probe24]
connect_debug_port u_ila_0/probe24 [get_nets [list frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_full]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe25]
set_property port_width 1 [get_debug_ports u_ila_0/probe25]
connect_debug_port u_ila_0/probe25 [get_nets [list frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_rd_en]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe26]
set_property port_width 1 [get_debug_ports u_ila_0/probe26]
connect_debug_port u_ila_0/probe26 [get_nets [list frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/fifo_wr_en]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe27]
set_property port_width 1 [get_debug_ports u_ila_0/probe27]
connect_debug_port u_ila_0/probe27 [get_nets [list frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/i_passdata_en]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe28]
set_property port_width 1 [get_debug_ports u_ila_0/probe28]
connect_debug_port u_ila_0/probe28 [get_nets [list frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_frame_error]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe29]
set_property port_width 1 [get_debug_ports u_ila_0/probe29]
connect_debug_port u_ila_0/probe29 [get_nets [list frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_pass_end]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe30]
set_property port_width 1 [get_debug_ports u_ila_0/probe30]
connect_debug_port u_ila_0/probe30 [get_nets [list frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_pass_rdy]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe31]
set_property port_width 1 [get_debug_ports u_ila_0/probe31]
connect_debug_port u_ila_0/probe31 [get_nets [list frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/o_pass_start]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe32]
set_property port_width 1 [get_debug_ports u_ila_0/probe32]
connect_debug_port u_ila_0/probe32 [get_nets [list frame_top_inst/frame_ctrl_inst/frame_resp_inst/ad_frm_bypass_inst/pass_flag]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe33]
set_property port_width 1 [get_debug_ports u_ila_0/probe33]
connect_debug_port u_ila_0/probe33 [get_nets [list frame_top_inst/user_rd_empty]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe34]
set_property port_width 1 [get_debug_ports u_ila_0/probe34]
connect_debug_port u_ila_0/probe34 [get_nets [list frame_top_inst/user_rd_en]]
create_debug_port u_ila_0 probe
set_property PROBE_TYPE DATA_AND_TRIGGER [get_debug_ports u_ila_0/probe35]
set_property port_width 1 [get_debug_ports u_ila_0/probe35]
connect_debug_port u_ila_0/probe35 [get_nets [list frame_top_inst/user_wr_valid]]
set_property C_CLK_INPUT_FREQ_HZ 300000000 [get_debug_cores dbg_hub]
set_property C_ENABLE_CLK_DIVIDER false [get_debug_cores dbg_hub]
set_property C_USER_SCAN_CHAIN 1 [get_debug_cores dbg_hub]
connect_debug_port dbg_hub/clk [get_nets o_x_clk_100M]
