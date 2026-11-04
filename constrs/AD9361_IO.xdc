set_property PACKAGE_PIN E3 [get_ports FPGA_SYSTEM_CLOCK]
set_property IOSTANDARD LVCMOS33 [get_ports FPGA_SYSTEM_CLOCK]



set_property PACKAGE_PIN V16 [get_ports SW_CTRL]
set_property PACKAGE_PIN V14 [get_ports SW_EN]

set_property PACKAGE_PIN D7 [get_ports FPGA_422_TX]
set_property PACKAGE_PIN E7 [get_ports FPGA_422_RX]

set_property IOSTANDARD LVCMOS33 [get_ports SW_CTRL]
set_property IOSTANDARD LVCMOS33 [get_ports SW_EN]
set_property IOSTANDARD LVCMOS33 [get_ports FPGA_422_TX]
set_property IOSTANDARD LVCMOS33 [get_ports FPGA_422_RX]

##set_property PACKAGE_PIN  [get_ports RF_EN]
##set_property IOSTANDARD LVCMOS33 [get_ports RF_EN]

set_property PACKAGE_PIN  B6 [get_ports TR_TX_en]
set_property PACKAGE_PIN  C6 [get_ports ANT_SW]
set_property PACKAGE_PIN  F4 [get_ports TR_SW_rx_en]
set_property PACKAGE_PIN  C5 [get_ports TR_SW_tx_en]
set_property IOSTANDARD LVCMOS33 [get_ports TR_SW_rx_en]
set_property IOSTANDARD LVCMOS33 [get_ports TR_SW_tx_en]
set_property IOSTANDARD LVCMOS33 [get_ports ANT_SW]
set_property IOSTANDARD LVCMOS33 [get_ports TR_TX_en]


###set_property PACKAGE_PIN A5 [get_ports FPGA_PZ_SPI_SEN]
###set_property PACKAGE_PIN F4 [get_ports FPGA_PZ_SPI_CLK]
###set_property PACKAGE_PIN C5 [get_ports FPGA_PZ_SPI_SDI]
###set_property PACKAGE_PIN B6 [get_ports FPGA_PZ_SPI_LD]
###set_property PACKAGE_PIN N17 [get_ports R_FPGA_TEST_0]
####set_property PACKAGE_PIN P18 [get_ports R_FPGA_TEST_1]
###
###
###
###
###set_property IOSTANDARD LVCMOS33 [get_ports FPGA_PZ_SPI_SEN]
###set_property IOSTANDARD LVCMOS33 [get_ports FPGA_PZ_SPI_CLK]
###set_property IOSTANDARD LVCMOS33 [get_ports FPGA_PZ_SPI_SDI]
###set_property IOSTANDARD LVCMOS33 [get_ports FPGA_PZ_SPI_LD]
###set_property IOSTANDARD LVCMOS33 [get_ports R_FPGA_TEST_0]
####set_property IOSTANDARD LVCMOS33 [get_ports R_FPGA_TEST_1]
####set_property IOSTANDARD LVCMOS33 [get_ports R_FPGA_TEST_1]
###


set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4 [current_design]
set_property BITSTREAM.CONFIG.CONFIGRATE 33 [current_design]



set_property PACKAGE_PIN L1 [get_ports {AD9361_X_P1_D_P[5]}]
set_property PACKAGE_PIN N2 [get_ports {AD9361_X_P1_D_P[4]}]
set_property PACKAGE_PIN U1 [get_ports {AD9361_X_P1_D_P[3]}]
set_property PACKAGE_PIN M3 [get_ports {AD9361_X_P1_D_P[2]}]
set_property PACKAGE_PIN K5 [get_ports {AD9361_X_P1_D_P[1]}]
set_property PACKAGE_PIN L6 [get_ports {AD9361_X_P1_D_P[0]}]

set_property PACKAGE_PIN M6 [get_ports {AD9361_X_P0_D_P[0]}]
set_property PACKAGE_PIN M4 [get_ports {AD9361_X_P0_D_P[1]}]
set_property PACKAGE_PIN P2 [get_ports {AD9361_X_P0_D_P[2]}]
set_property PACKAGE_PIN R1 [get_ports {AD9361_X_P0_D_P[3]}]
set_property PACKAGE_PIN V7 [get_ports {AD9361_X_P0_D_P[4]}]
set_property PACKAGE_PIN U9 [get_ports {AD9361_X_P0_D_P[5]}]

set_property IOSTANDARD LVDS_25 [get_ports AD9361_X_P0_D_P*]
set_property IOSTANDARD LVDS_25 [get_ports {AD9361_X_P0_D_N[5]}]
set_property IOSTANDARD LVDS_25 [get_ports {AD9361_X_P0_D_N[4]}]
set_property IOSTANDARD LVDS_25 [get_ports {AD9361_X_P0_D_N[3]}]
set_property IOSTANDARD LVDS_25 [get_ports {AD9361_X_P0_D_N[2]}]
set_property IOSTANDARD LVDS_25 [get_ports {AD9361_X_P0_D_N[1]}]
set_property IOSTANDARD LVDS_25 [get_ports {AD9361_X_P0_D_N[0]}]
set_property IOSTANDARD LVDS_25 [get_ports AD9361_X_P1_D_P*]
set_property IOSTANDARD LVDS_25 [get_ports {AD9361_X_P1_D_N[5]}]
set_property IOSTANDARD LVDS_25 [get_ports {AD9361_X_P1_D_N[4]}]
set_property IOSTANDARD LVDS_25 [get_ports {AD9361_X_P1_D_N[3]}]
set_property IOSTANDARD LVDS_25 [get_ports {AD9361_X_P1_D_N[2]}]
set_property IOSTANDARD LVDS_25 [get_ports {AD9361_X_P1_D_N[1]}]
set_property IOSTANDARD LVDS_25 [get_ports {AD9361_X_P1_D_N[0]}]



set_property PACKAGE_PIN P4 [get_ports AD9361_X_DATA_CLK_P]
set_property IOSTANDARD LVDS_25 [get_ports AD9361_X_DATA_CLK_P]


set_property PACKAGE_PIN R3 [get_ports AD9361_X_RX_FRAME_P]
set_property IOSTANDARD LVDS_25 [get_ports AD9361_X_RX_FRAME_P]
set_property IOSTANDARD LVDS_25 [get_ports AD9361_X_RX_FRAME_N]

set_property PACKAGE_PIN T5 [get_ports AD9361_X_FB_CLK_P]
set_property IOSTANDARD LVDS_25 [get_ports AD9361_X_FB_CLK_P]
set_property IOSTANDARD LVDS_25 [get_ports AD9361_X_FB_CLK_N]

set_property PACKAGE_PIN N5 [get_ports AD9361_X_TX_FRAME_P]
set_property IOSTANDARD LVDS_25 [get_ports AD9361_X_TX_FRAME_P]
set_property IOSTANDARD LVDS_25 [get_ports AD9361_X_TX_FRAME_N]

set_property PACKAGE_PIN B14 [get_ports AD9361_X_RESET]
set_property IOSTANDARD LVCMOS25 [get_ports AD9361_X_RESET]

set_property PACKAGE_PIN B17 [get_ports AD9361_X_ENABLE]
set_property IOSTANDARD LVCMOS25 [get_ports AD9361_X_ENABLE]

set_property PACKAGE_PIN B18 [get_ports AD9361_X_TXNRX]
set_property IOSTANDARD LVCMOS25 [get_ports AD9361_X_TXNRX]

set_property PACKAGE_PIN C12 [get_ports AD9361_X_SPI_CSN]
set_property IOSTANDARD LVCMOS25 [get_ports AD9361_X_SPI_CSN]

set_property PACKAGE_PIN H16 [get_ports AD9361_X_SPI_SCLK]
set_property IOSTANDARD LVCMOS25 [get_ports AD9361_X_SPI_SCLK]

set_property PACKAGE_PIN D14 [get_ports AD9361_X_SPI_SDIN]
set_property IOSTANDARD LVCMOS25 [get_ports AD9361_X_SPI_SDIN]

set_property PACKAGE_PIN C14 [get_ports AD9361_X_SPI_SDOUT]
set_property IOSTANDARD LVCMOS25 [get_ports AD9361_X_SPI_SDOUT]

set_property PACKAGE_PIN B11 [get_ports {AD9361_X_CTRL_IN[0]}]
set_property PACKAGE_PIN B12 [get_ports {AD9361_X_CTRL_IN[1]}]
set_property PACKAGE_PIN A14 [get_ports {AD9361_X_CTRL_IN[2]}]
set_property PACKAGE_PIN A13 [get_ports {AD9361_X_CTRL_IN[3]}]
set_property IOSTANDARD LVCMOS25 [get_ports {AD9361_X_CTRL_IN[3]}]
set_property IOSTANDARD LVCMOS25 [get_ports {AD9361_X_CTRL_IN[2]}]
set_property IOSTANDARD LVCMOS25 [get_ports {AD9361_X_CTRL_IN[1]}]
set_property IOSTANDARD LVCMOS25 [get_ports {AD9361_X_CTRL_IN[0]}]

set_property PACKAGE_PIN A11 [get_ports {AD9361_X_CTRL_OUT[0]}]
set_property PACKAGE_PIN D13 [get_ports {AD9361_X_CTRL_OUT[1]}]
set_property PACKAGE_PIN A15 [get_ports {AD9361_X_CTRL_OUT[2]}]
set_property PACKAGE_PIN D12 [get_ports {AD9361_X_CTRL_OUT[3]}]
set_property PACKAGE_PIN F13 [get_ports {AD9361_X_CTRL_OUT[4]}]
set_property PACKAGE_PIN A16 [get_ports {AD9361_X_CTRL_OUT[5]}]
set_property PACKAGE_PIN F14 [get_ports {AD9361_X_CTRL_OUT[6]}]
set_property PACKAGE_PIN B16 [get_ports {AD9361_X_CTRL_OUT[7]}]
set_property IOSTANDARD LVCMOS25 [get_ports {AD9361_X_CTRL_OUT[7]}]
set_property IOSTANDARD LVCMOS25 [get_ports {AD9361_X_CTRL_OUT[6]}]
set_property IOSTANDARD LVCMOS25 [get_ports {AD9361_X_CTRL_OUT[5]}]
set_property IOSTANDARD LVCMOS25 [get_ports {AD9361_X_CTRL_OUT[4]}]
set_property IOSTANDARD LVCMOS25 [get_ports {AD9361_X_CTRL_OUT[3]}]
set_property IOSTANDARD LVCMOS25 [get_ports {AD9361_X_CTRL_OUT[2]}]
set_property IOSTANDARD LVCMOS25 [get_ports {AD9361_X_CTRL_OUT[1]}]
set_property IOSTANDARD LVCMOS25 [get_ports {AD9361_X_CTRL_OUT[0]}]

set_property DIFF_TERM TRUE [get_ports AD9361_X_DATA_CLK_P]
set_property DIFF_TERM TRUE [get_ports AD9361_X_DATA_CLK_N]

set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]

#set_clock_groups -asynchronous -group [get_clocks -of_objects [get_pins ClockGen/ClockGenOSC/inst/mmcm_adv_inst/CLKOUT0]] -group [get_clocks -of_objects [get_pins ClockGen/ClockGenC/inst/mmcm_adv_inst/CLKOUT0]] -group [get_clocks -of_objects [get_pins ClockGen/ClockGenC/inst/mmcm_adv_inst/CLKOUT1]] -group [get_clocks -of_objects [get_pins ClockGen/ClockGenX/inst/mmcm_adv_inst/CLKOUT0]] -group [get_clocks -of_objects [get_pins ClockGen/ClockGenX/inst/mmcm_adv_inst/CLKOUT1]]

set_clock_groups -asynchronous -group [get_clocks -of_objects [get_pins ClockGen/ClockGenX/inst/mmcm_adv_inst/CLKOUT0]] -group [get_clocks -of_objects [get_pins ClockGen/ClockGenX/inst/mmcm_adv_inst/CLKOUT1]]

