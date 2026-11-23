set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property CFGBVS VCCO        [current_design]

# GT
set_property PACKAGE_PIN Y2  [get_ports gt_rxp_in_0_i]
set_property PACKAGE_PIN AA4 [get_ports gt_txp_out_0_o]
set_property PACKAGE_PIN V2  [get_ports gt_rxp_in_1_i]
set_property PACKAGE_PIN W4  [get_ports gt_txp_out_1_o]

# 156.25 MHz CLK
# set REFCLK_PERIOD 6.400
# create_clock -period $REFCLK_PERIOD -name gt_refclk [get_ports gt_refclk_p]
set REFCLK_PERIOD [get_property PERIOD [get_clocks -of_objects [get_ports gt_refclk_p_i]]]
set_property PACKAGE_PIN V6 [get_ports gt_refclk_p_i]

# 125 MHz CLK
set_property PACKAGE_PIN Y23  [get_ports clk_125m_p_i]
set_property PACKAGE_PIN AA23 [get_ports clk_125m_n_i]
set_property IOSTANDARD  LVDS [get_ports clk_125m_p_i]
set_property IOSTANDARD  LVDS [get_ports clk_125m_n_i]
create_clock -period 8.000 -name clk_125m [get_ports clk_125m_p_i]

# CLK_SEL
# set_property PACKAGE_PIN AF8      [get_ports xge_refclk_sel_o]
# set_property PACKAGE_PIN AP11     [get_ports clk_125m_sel_o]
# set_property IOSTANDARD  LVCMOS33 [get_ports {xge_refclk_sel_o}]
# set_property IOSTANDARD  LVCMOS33 [get_ports {clk_125m_sel_o}]

# LED
set_property PACKAGE_PIN AK8      [get_ports {led_link_o[0]}]
set_property PACKAGE_PIN AJ9      [get_ports {led_link_o[1]}]
set_property IOSTANDARD  LVCMOS33 [get_ports {led_link_o[*]}]

# dc_fifo
set_max_delay $REFCLK_PERIOD -datapath_only \
  -from [get_cells -hierarchical -filter {NAME =~ *wr_ptr_gray_reg*}] \
  -to   [get_cells -hierarchical -filter {NAME =~ *wr_ptr_gray_s1_reg*}]
set_bus_skew $REFCLK_PERIOD \
  -from [get_cells -hierarchical -filter {NAME =~ *wr_ptr_gray_reg*}] \
  -to   [get_cells -hierarchical -filter {NAME =~ *wr_ptr_gray_s1_reg*}]

set_max_delay $REFCLK_PERIOD -datapath_only \
  -from [get_cells -hierarchical -filter {NAME =~ *rd_ptr_gray_reg*}] \
  -to   [get_cells -hierarchical -filter {NAME =~ *rd_ptr_gray_s1_reg*}]
set_bus_skew $REFCLK_PERIOD \
  -from [get_cells -hierarchical -filter {NAME =~ *rd_ptr_gray_reg*}] \
  -to   [get_cells -hierarchical -filter {NAME =~ *rd_ptr_gray_s1_reg*}]

set_property ASYNC_REG TRUE [get_cells -hierarchical -filter { NAME =~ *gray_s1_reg* || NAME =~ *gray_s2_reg* }]

set_property ram_style block [get_cells -hierarchical -filter { NAME =~ *ram_inst/mem* }]
set_property dont_touch true [get_cells -hierarchical -filter { NAME =~ *fifo_rd_ptr_bin_reg* || NAME =~ *wr_ptr_bin_reg* }]

# dc_fifo_wrapper
set_max_delay $REFCLK_PERIOD -datapath_only \
  -from [get_cells -hierarchical -filter {NAME =~ *wrapper*/ready_cnt_gray_reg* || NAME =~ *wrapper*/ready_cnt_bin_reg*}] \
  -to   [get_cells -hierarchical -filter {NAME =~ *wrapper*/ready_cnt_gray_s1_reg*}]
set_bus_skew $REFCLK_PERIOD \
  -from [get_cells -hierarchical -filter {NAME =~ *wrapper*/ready_cnt_gray_reg* || NAME =~ *wrapper*/ready_cnt_bin_reg*}] \
  -to   [get_cells -hierarchical -filter {NAME =~ *wrapper*/ready_cnt_gray_s1_reg*}]

set_max_delay $REFCLK_PERIOD -datapath_only \
  -from [get_cells -hierarchical -filter {NAME =~ *wrapper*/rd_cnt_gray_reg* || NAME =~ *wrapper*/rd_cnt_bin_reg*}] \
  -to   [get_cells -hierarchical -filter {NAME =~ *wrapper*/rd_cnt_gray_s1_reg*}]
set_bus_skew $REFCLK_PERIOD \
  -from [get_cells -hierarchical -filter {NAME =~ *wrapper*/rd_cnt_gray_reg* || NAME =~ *wrapper*/rd_cnt_bin_reg*}] \
  -to   [get_cells -hierarchical -filter {NAME =~ *wrapper*/rd_cnt_gray_s1_reg*}]

set_property ASYNC_REG TRUE [get_cells -hierarchical -filter { NAME =~ *wrapper*/*_rst_s_reg* || NAME =~ *wrapper*/*_status_s_reg* || NAME =~ *wrapper*/*fault_s_reg* || NAME =~ *wrapper*/*_link_s_reg* }]

# wrapper flags
set_max_delay $REFCLK_PERIOD -datapath_only \
  -from [get_clocks -of_objects [get_pins ip/rx_clk_out_0]] \
  -to   [get_cells -hierarchical -filter {NAME =~ *wrapper*/bad_reg_reg*}]

# reset
set_max_delay $REFCLK_PERIOD -datapath_only \
  -from [get_clocks -of_objects [get_pins ip/tx_clk_out_1]] \
  -to   [get_cells -hierarchical -filter {NAME =~ *wrapper*/tx_rst_s_reg[0]}]
set_max_delay $REFCLK_PERIOD -datapath_only \
  -from [get_clocks -of_objects [get_pins ip/rx_clk_out_0]] \
  -to   [get_cells -hierarchical -filter {NAME =~ *wrapper*/rx_rst_s_reg[0]}]

# link
set_max_delay $REFCLK_PERIOD -datapath_only \
  -from [get_clocks -of_objects [get_pins ip/rx_clk_out_0]] \
  -to   [get_cells -hierarchical -filter {NAME =~ *wrapper*/rx_status_s_reg[0] || NAME =~ *wrapper*/rx_lfault_s_reg[0]}]
set_max_delay $REFCLK_PERIOD -datapath_only \
  -from [get_clocks -of_objects [get_pins ip/rx_clk_out_1]] \
  -to   [get_cells -hierarchical -filter {NAME =~ *wrapper*/tx_status_s_reg[0] || NAME =~ *wrapper*/tx_rfault_s_reg[0]}]

# LED
set_max_delay 8.000 -datapath_only \
  -from [get_clocks -of_objects [get_pins ip/rx_clk_out_0]] \
  -to   [get_cells -hierarchical -filter {NAME =~ *wrapper*/rx_link_s_reg[0]}]
set_max_delay 8.000 -datapath_only \
  -from [get_clocks -of_objects [get_pins ip/tx_clk_out_1]] \
  -to   [get_cells -hierarchical -filter {NAME =~ *wrapper*/tx_link_s_reg[0]}]

set_false_path -to [get_ports {led_link_o[*]}]

