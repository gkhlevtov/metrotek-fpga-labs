module eth_top #(
    parameter int RST_BITS        = 32,
    parameter int FIFO_AWIDTH     = 14,
    parameter int FIFO_FLAG_AW    = 12,
    parameter int MAX_PACKET_LEN  = 1530,
    parameter int MIN_PACKET_LEN  = 64,
    parameter int FIFO_REG_OUT    = 1,
    parameter int DROP_BAD_FRAMES = 1,
    parameter int LINK_CONTROL    = 1
  )(
    input  logic       gt_refclk_p_i,
    input  logic       gt_refclk_n_i,

    input  logic       clk_125m_p_i,
    input  logic       clk_125m_n_i,

    input  logic       gt_rxp_in_0_i,
    input  logic       gt_rxn_in_0_i,

    input  logic       gt_rxp_in_1_i,
    input  logic       gt_rxn_in_1_i,

    output logic       gt_txp_out_0_o,
    output logic       gt_txn_out_0_o,

    output logic       gt_txp_out_1_o,
    output logic       gt_txn_out_1_o,

    output logic [1:0] led_link_o
  );

  logic                dclk;
  logic                dclk_ibuf;
  logic                sys_reset   = 1'b1;
  logic [RST_BITS-1:0] reset_train = '1;
  logic [3:0]          ipg_value_1 = 4'd8;
  IBUFDS #(
      .DIFF_TERM    ( "FALSE"      ),
      .IBUF_LOW_PWR ( "FALSE"      ),
      .IOSTANDARD   ( "DEFAULT"    )
    ) ibufds_dclk_inst (
      .I            ( clk_125m_p_i ),
      .IB           ( clk_125m_n_i ),
      .O            ( dclk_ibuf    )
    );

  BUFG bufg_dclk_inst (
      .I ( dclk_ibuf ),
      .O ( dclk      )
    );

  always_ff @( posedge dclk )
    begin
      sys_reset   <= reset_train[0];
      reset_train <= reset_train >> 1;
    end

  logic        rx_clk_out_0;
  logic        rx_clk_out_1;
  logic        tx_clk_out_1;
  logic        user_rx_reset_0;
  logic        user_tx_reset_1;

  logic        rx_axis_tvalid_0;
  logic [63:0] rx_axis_tdata_0;
  logic        rx_axis_tlast_0;
  logic [7:0]  rx_axis_tkeep_0;
  logic        rx_axis_tuser_0;

  logic        tx_axis_tready_1;
  logic        tx_unfout_1;
  logic        tx_axis_tvalid_1;
  logic [63:0] tx_axis_tdata_1;
  logic        tx_axis_tlast_1;
  logic [7:0]  tx_axis_tkeep_1;
  logic        tx_axis_tuser_1;

  logic        stat_rx_status_0;
  logic        stat_rx_local_fault_0;
  logic        stat_rx_status_1;
  logic        stat_rx_remote_fault_1;

  logic        rx_link_ok;
  logic        tx_link_ok;

  assign led_link_o = { tx_link_ok, rx_link_ok };

  dc_fifo_wrapper #(
      .AWIDTH                   ( FIFO_AWIDTH            ),
      .FLAG_AWIDTH              ( FIFO_FLAG_AW           ),
      .MAX_PACKET_LEN           ( MAX_PACKET_LEN         ),
      .REGISTER_OUTPUT          ( FIFO_REG_OUT           ),
      .DROP_BAD_FRAMES          ( DROP_BAD_FRAMES        ),
      .LINK_CONTROL             ( LINK_CONTROL           )
    ) wrapper (
      .dclk_i                   ( dclk                   ),
      .rx_clk_out_0_i           ( rx_clk_out_0           ),
      .tx_clk_out_1_i           ( tx_clk_out_1           ),
      .sys_reset_i              ( sys_reset              ),
      .user_rx_reset_0_i        ( user_rx_reset_0        ),
      .user_tx_reset_1_i        ( user_tx_reset_1        ),
      .rx_axis_tvalid_0_i       ( rx_axis_tvalid_0       ),
      .rx_axis_tdata_0_i        ( rx_axis_tdata_0        ),
      .rx_axis_tlast_0_i        ( rx_axis_tlast_0        ),
      .rx_axis_tkeep_0_i        ( rx_axis_tkeep_0        ),
      .rx_axis_tuser_0_i        ( rx_axis_tuser_0        ),
      .tx_axis_tready_1_i       ( tx_axis_tready_1       ),
      .tx_unfout_1_i            ( tx_unfout_1            ),
      .tx_axis_tvalid_1_o       ( tx_axis_tvalid_1       ),
      .tx_axis_tdata_1_o        ( tx_axis_tdata_1        ),
      .tx_axis_tlast_1_o        ( tx_axis_tlast_1        ),
      .tx_axis_tkeep_1_o        ( tx_axis_tkeep_1        ),
      .tx_axis_tuser_1_o        ( tx_axis_tuser_1        ),
      .stat_rx_status_0_i       ( stat_rx_status_0       ),
      .stat_rx_local_fault_0_i  ( stat_rx_local_fault_0  ),
      .stat_rx_status_1_i       ( stat_rx_status_1       ),
      .stat_rx_remote_fault_1_i ( stat_rx_remote_fault_1 ),
      .rx_link_ok_o             ( rx_link_ok             ),
      .tx_link_ok_o             ( tx_link_ok             )
    );

  xxv_ethernet_0 ip (
      .gt_refclk_p                     ( gt_refclk_p_i           ),
      .gt_refclk_n                     ( gt_refclk_n_i           ),
      .sys_reset                       ( sys_reset               ),
      .dclk                            ( dclk                    ),
      .qpllreset_in_0                  ( 1'b0                    ),
      .gt_rxp_in_0                     ( gt_rxp_in_0_i           ),
      .gt_rxn_in_0                     ( gt_rxn_in_0_i           ),
      .gt_txp_out_0                    ( gt_txp_out_0_o          ),
      .gt_txn_out_0                    ( gt_txn_out_0_o          ),
      .rx_core_clk_0                   ( rx_clk_out_0            ),
      .rx_clk_out_0                    ( rx_clk_out_0            ),
      .rx_reset_0                      ( 1'b0                    ),
      .user_rx_reset_0                 ( user_rx_reset_0         ),
      .rx_axis_tvalid_0                ( rx_axis_tvalid_0        ),
      .rx_axis_tdata_0                 ( rx_axis_tdata_0         ),
      .rx_axis_tlast_0                 ( rx_axis_tlast_0         ),
      .rx_axis_tkeep_0                 ( rx_axis_tkeep_0         ),
      .rx_axis_tuser_0                 ( rx_axis_tuser_0         ),
      .stat_rx_local_fault_0           ( stat_rx_local_fault_0   ),
      .stat_rx_status_0                ( stat_rx_status_0        ),
      .tx_reset_0                      ( 1'b0                    ),
      .tx_axis_tvalid_0                ( 1'b0                    ),
      .tx_axis_tdata_0                 ( 64'd0                   ),
      .tx_axis_tlast_0                 ( 1'b0                    ),
      .tx_axis_tkeep_0                 ( 8'd0                    ),
      .tx_axis_tuser_0                 ( 1'b0                    ),
      .tx_preamblein_0                 ( 56'd0                   ),
      .gt_loopback_in_0                ( 3'b000                  ),
      .ctl_rx_test_pattern_0           ( 1'b0                    ),
      .ctl_rx_test_pattern_enable_0    ( 1'b0                    ),
      .ctl_rx_data_pattern_select_0    ( 1'b0                    ),
      .ctl_rx_enable_0                 ( 1'b1                    ),
      .ctl_rx_delete_fcs_0             ( 1'b0                    ),
      .ctl_rx_ignore_fcs_0             ( 1'b0                    ),
      .ctl_rx_max_packet_len_0         ( 15'( MAX_PACKET_LEN )   ),
      .ctl_rx_min_packet_len_0         ( 8'( MIN_PACKET_LEN )    ),
      .ctl_rx_custom_preamble_enable_0 ( 1'b0                    ),
      .ctl_rx_check_sfd_0              ( 1'b1                    ),
      .ctl_rx_check_preamble_0         ( 1'b1                    ),
      .ctl_rx_process_lfi_0            ( 1'b0                    ),
      .ctl_rx_force_resync_0           ( 1'b0                    ),
      .ctl_tx_test_pattern_0           ( 1'b0                    ),
      .ctl_tx_test_pattern_enable_0    ( 1'b0                    ),
      .ctl_tx_test_pattern_select_0    ( 1'b0                    ),
      .ctl_tx_data_pattern_select_0    ( 1'b0                    ),
      .ctl_tx_test_pattern_seed_a_0    ( 58'd0                   ),
      .ctl_tx_test_pattern_seed_b_0    ( 58'd0                   ),
      .ctl_tx_enable_0                 ( 1'b1                    ),
      .ctl_tx_fcs_ins_enable_0         ( 1'b0                    ),
      .ctl_tx_ipg_value_0              ( 4'd12                   ),
      .ctl_tx_send_lfi_0               ( 1'b0                    ),
      .ctl_tx_send_rfi_0               ( 1'b0                    ),
      .ctl_tx_send_idle_0              ( 1'b0                    ),
      .ctl_tx_custom_preamble_enable_0 ( 1'b0                    ),
      .ctl_tx_ignore_fcs_0             ( 1'b0                    ),
      .gtwiz_reset_tx_datapath_0       ( 1'b0                    ),
      .gtwiz_reset_rx_datapath_0       ( 1'b0                    ),
      .txoutclksel_in_0                ( 3'b101                  ),
      .rxoutclksel_in_0                ( 3'b101                  ),
      .gt_rxp_in_1                     ( gt_rxp_in_1_i           ),
      .gt_rxn_in_1                     ( gt_rxn_in_1_i           ),
      .gt_txp_out_1                    ( gt_txp_out_1_o          ),
      .gt_txn_out_1                    ( gt_txn_out_1_o          ),
      .tx_clk_out_1                    ( tx_clk_out_1            ),
      .rx_core_clk_1                   ( rx_clk_out_1            ),
      .rx_clk_out_1                    ( rx_clk_out_1            ),
      .rx_reset_1                      ( 1'b0                    ),
      .stat_rx_remote_fault_1          ( stat_rx_remote_fault_1  ),
      .stat_rx_status_1                ( stat_rx_status_1        ),
      .tx_reset_1                      ( 1'b0                    ),
      .user_tx_reset_1                 ( user_tx_reset_1         ),
      .tx_axis_tready_1                ( tx_axis_tready_1        ),
      .tx_axis_tvalid_1                ( tx_axis_tvalid_1        ),
      .tx_axis_tdata_1                 ( tx_axis_tdata_1         ),
      .tx_axis_tlast_1                 ( tx_axis_tlast_1         ),
      .tx_axis_tkeep_1                 ( tx_axis_tkeep_1         ),
      .tx_axis_tuser_1                 ( tx_axis_tuser_1         ),
      .tx_unfout_1                     ( tx_unfout_1             ),
      .tx_preamblein_1                 ( 56'd0                   ),
      .gt_loopback_in_1                ( 3'b000                  ),
      .ctl_rx_test_pattern_1           ( 1'b0                    ),
      .ctl_rx_test_pattern_enable_1    ( 1'b0                    ),
      .ctl_rx_data_pattern_select_1    ( 1'b0                    ),
      .ctl_rx_enable_1                 ( 1'b1                    ),
      .ctl_rx_delete_fcs_1             ( 1'b0                    ),
      .ctl_rx_ignore_fcs_1             ( 1'b0                    ),
      .ctl_rx_max_packet_len_1         ( 15'( MAX_PACKET_LEN )   ),
      .ctl_rx_min_packet_len_1         ( 8'( MIN_PACKET_LEN )    ),
      .ctl_rx_custom_preamble_enable_1 ( 1'b0                    ),
      .ctl_rx_check_sfd_1              ( 1'b1                    ),
      .ctl_rx_check_preamble_1         ( 1'b1                    ),
      .ctl_rx_process_lfi_1            ( 1'b0                    ),
      .ctl_rx_force_resync_1           ( 1'b0                    ),
      .ctl_tx_test_pattern_1           ( 1'b0                    ),
      .ctl_tx_test_pattern_enable_1    ( 1'b0                    ),
      .ctl_tx_test_pattern_select_1    ( 1'b0                    ),
      .ctl_tx_data_pattern_select_1    ( 1'b0                    ),
      .ctl_tx_test_pattern_seed_a_1    ( 58'd0                   ),
      .ctl_tx_test_pattern_seed_b_1    ( 58'd0                   ),
      .ctl_tx_enable_1                 ( 1'b1                    ),
      .ctl_tx_fcs_ins_enable_1         ( 1'b0                    ),
      .ctl_tx_ipg_value_1              ( ipg_value_1             ),
      .ctl_tx_send_lfi_1               ( 1'b0                    ),
      .ctl_tx_send_rfi_1               ( 1'b0                    ),
      .ctl_tx_send_idle_1              ( 1'b0                    ),
      .ctl_tx_custom_preamble_enable_1 ( 1'b0                    ),
      .ctl_tx_ignore_fcs_1             ( 1'b0                    ),
      .gtwiz_reset_tx_datapath_1       ( 1'b0                    ),
      .gtwiz_reset_rx_datapath_1       ( 1'b0                    ),
      .txoutclksel_in_1                ( 3'b101                  ),
      .rxoutclksel_in_1                ( 3'b101                  )
    );
endmodule

