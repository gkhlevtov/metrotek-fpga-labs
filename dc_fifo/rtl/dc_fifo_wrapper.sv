module dc_fifo_wrapper #(
    parameter int AWIDTH          = 12,
    parameter int FLAG_AWIDTH     = 8,
    parameter int MAX_PACKET_LEN  = 1526,
    parameter int REGISTER_OUTPUT = 1,
    parameter int DROP_BAD_FRAMES = 1,
    parameter int LINK_CONTROL    = 1
  )(
    input  logic        dclk_i,
    input  logic        rx_clk_out_0_i,
    input  logic        tx_clk_out_1_i,

    input  logic        sys_reset_i,
    input  logic        user_rx_reset_0_i,
    input  logic        user_tx_reset_1_i,

    input  logic        rx_axis_tvalid_0_i,
    input  logic [63:0] rx_axis_tdata_0_i,
    input  logic        rx_axis_tlast_0_i,
    input  logic [7:0]  rx_axis_tkeep_0_i,
    input  logic        rx_axis_tuser_0_i,

    input  logic        tx_axis_tready_1_i,
    input  logic        tx_unfout_1_i,
    output logic        tx_axis_tvalid_1_o,
    output logic [63:0] tx_axis_tdata_1_o,
    output logic        tx_axis_tlast_1_o,
    output logic [7:0]  tx_axis_tkeep_1_o,
    output logic        tx_axis_tuser_1_o,

    input  logic        stat_rx_status_0_i,
    input  logic        stat_rx_local_fault_0_i,
    input  logic        stat_rx_status_1_i,
    input  logic        stat_rx_remote_fault_1_i,

    output logic        rx_link_ok_o,
    output logic        tx_link_ok_o
  );

  typedef struct packed {
    logic        user;
    logic        last;
    logic [7:0]  keep;
    logic [63:0] data;
  } axis_word_t;

  localparam int DWIDTH      = $bits( axis_word_t );
  localparam int MARGIN      = 4;
  localparam int SYNC_DELAY  = 4;
  localparam int DEPTH       = 2 ** AWIDTH;
  localparam int FRAMES      = 2 ** FLAG_AWIDTH;
  localparam int CWIDTH      = FLAG_AWIDTH + 1;
  localparam int MAX_BEATS   = ( MAX_PACKET_LEN + 7 ) / 8;
  localparam int SPACE_LIMIT = DEPTH - MAX_BEATS - MARGIN;
  localparam int BEAT_W      = $clog2( MAX_BEATS + 1 );
  localparam int SHOWAHEAD   = 1;

  localparam axis_word_t ABORT_WORD = '{ user: 1'b1,
                                         last: 1'b1,
                                         keep: 8'hFF,
                                         data: 64'd0 };

  // Registered input
  axis_word_t            rx_word;
  axis_word_t            rx_word_reg;
  logic                  valid_reg;
  logic                  link_reg;

  // FIFO ports
  axis_word_t            wr_word;
  axis_word_t            fifo_wdata;
  logic                  fifo_wrreq;
  logic [AWIDTH:0]       fifo_wrusedw;
  logic                  fifo_full;
  axis_word_t            fifo_rdata;
  logic                  fifo_empty;
  logic                  fifo_rdreq;

  logic                  wr_rst;
  logic                  rd_rst;

  // Frame flags and counters
  logic [BEAT_W-1:0]     beat_cnt;

  logic                  bad_mem [FRAMES];
  logic [CWIDTH-1:0]     wr_cnt_bin;
  logic [CWIDTH-1:0]     ready_cnt_bin;
  logic [CWIDTH-1:0]     ready_cnt_gray;
  logic [CWIDTH-1:0]     ready_cnt_bin_next;
  logic [SYNC_DELAY-1:0] done_delay;

  logic [CWIDTH-1:0]     rd_cnt_gray;
  logic [CWIDTH-1:0]     rd_cnt_gray_s1;
  logic [CWIDTH-1:0]     rd_cnt_gray_s2;
  logic [CWIDTH-1:0]     rd_cnt_bin_wr;
  logic [CWIDTH-1:0]     inflight;

  logic                  ignore;
  logic                  abort;
  logic                  space_ok;
  logic                  accept_beat;
  logic                  truncated;
  logic                  last_word;
  logic                  err_word;
  logic                  frame_done;
  logic                  drop_new_frame;

  logic [CWIDTH-1:0]     ready_cnt_gray_s1;
  logic [CWIDTH-1:0]     ready_cnt_gray_s2;
  logic [CWIDTH-1:0]     ready_cnt_bin_rd;
  logic [CWIDTH-1:0]     rd_cnt_bin;

  logic                  bad_reg;
  logic [CWIDTH-1:0]     bad_idx_reg;
  logic                  bad_vld_reg;
  logic                  flag_valid;
  logic                  go;
  logic [CWIDTH-1:0]     flag_idx;
  logic                  flag_pkt_ready;

  logic                  frame_active;
  logic                  pend_reg;
  logic                  sink_ok_reg;
  logic                  discard_flush;
  logic                  discard_bad;
  logic                  discard_now;
  logic                  consume;
  logic                  w_last;
  logic                  w_user;

  logic                  rx_link_ok;
  logic                  tx_link_ok;
  
  logic                  cur_discard_reg;
  // logic                  cur_flush_reg;

  // Synchronizers
  logic [1:0]            tx_rst_s;
  logic [1:0]            rx_rst_s;

  logic [1:0]            rx_status_s;
  logic [1:0]            rx_lfault_s;
  logic [1:0]            tx_status_s;
  logic [1:0]            tx_rfault_s;

  logic [1:0]            rx_link_s;
  logic [1:0]            tx_link_s;

  // Error statistics
  /*
  logic [31:0]           dropped_frames_o;
  logic [31:0]           truncated_frames_o;
  logic [31:0]           ignored_frames_o;
  logic [31:0]           aborted_frames_o;
  logic                  lost_beat_o;
  logic [31:0]           discarded_bad_o;
  logic [31:0]           flushed_frames_o;
  logic                  underrun_o;
  logic                  tx_underflow_o;
  */

  enum logic [1:0] { IDLE_S,
                     ACC_S,
                     DROP_S } state, next_state;

  // DEBUG
  /*
  logic [26:0] sec_cnt   = '0;
  logic        sec_pulse = 1'b0;

  logic [31:0] rx_cnt = '0;
  logic [31:0] tx_cnt = '0;

  (* MARK_DEBUG = "TRUE" *) logic [31:0]        rx_freq = '0;
  (* MARK_DEBUG = "TRUE" *) logic [31:0]        tx_freq = '0;
  (* MARK_DEBUG = "TRUE" *) logic signed [31:0] diff    = '0;
  
  always_ff @( posedge dclk_i )
    begin
      if( sec_cnt == 27'd124_999_999 )
        begin
          sec_cnt   <= '0;
          sec_pulse <= 1'b1;
        end
      else
        begin
          sec_cnt   <= sec_cnt + 1'd1;
          sec_pulse <= 1'b0;
        end
    end

  always_ff @( posedge rx_clk_out_0_i )
    begin
      if( sec_pulse )
        begin
          rx_freq <= rx_cnt;
          rx_cnt  <= '0;
        end
      else
        rx_cnt <= rx_cnt + 1'd1;
    end

  always_ff @( posedge tx_clk_out_1_i )
    begin
      if( sec_pulse )
        begin
          tx_freq <= tx_cnt;
          tx_cnt  <= '0;
        end
      else
        tx_cnt <= tx_cnt + 1'd1;
    end

  always_ff @( posedge dclk_i )
    begin
      diff <= signed'( rx_freq ) - signed'( tx_freq );
    end
  */
  
  dc_fifo #(
      .DWIDTH          ( DWIDTH          ),
      .AWIDTH          ( AWIDTH          ),
      .SHOWAHEAD       ( SHOWAHEAD       ),
      .REGISTER_OUTPUT ( REGISTER_OUTPUT )
    ) dc_fifo_inst (
      .wr_clk_i        ( rx_clk_out_0_i  ),
      .rd_clk_i        ( tx_clk_out_1_i  ),
      .wr_rst_i        ( wr_rst          ),
      .rd_rst_i        ( rd_rst          ),
      .data_i          ( fifo_wdata      ),
      .wrreq_i         ( fifo_wrreq      ),
      .rdreq_i         ( fifo_rdreq      ),
      .data_o          ( fifo_rdata      ),
      .wrusedw_o       ( fifo_wrusedw    ),
      .rdusedw_o       (                 ),
      .full_o          ( fifo_full       ),
      .almost_full_o   (                 ),
      .empty_o         ( fifo_empty      ),
      .almost_empty_o  (                 )
    );

  function automatic logic [CWIDTH-1:0] bin2gray( input logic [CWIDTH-1:0] bin );
    return ( bin >> 1 ) ^ bin;
  endfunction

  function automatic logic [CWIDTH-1:0] gray2bin( input logic [CWIDTH-1:0] gray );
    logic [CWIDTH-1:0] bin;
    bin[CWIDTH-1] = gray[CWIDTH-1];

    for( int i = CWIDTH - 2; i >= 0; i = i - 1 )
      bin[i] = bin[i+1] ^ gray[i];
    return bin;
  endfunction

  always_ff @( posedge rx_clk_out_0_i )
    begin
      tx_rst_s <= { tx_rst_s[0], user_tx_reset_1_i };
      wr_rst   <= user_rx_reset_0_i | tx_rst_s[1];
    end

  always_ff @( posedge tx_clk_out_1_i )
    begin
      rx_rst_s <= { rx_rst_s[0], user_rx_reset_0_i };
      rd_rst   <= user_tx_reset_1_i | rx_rst_s[1];
    end

  always_ff @( posedge rx_clk_out_0_i )
    begin
      rx_status_s <= { rx_status_s[0], stat_rx_status_0_i      };
      rx_lfault_s <= { rx_lfault_s[0], stat_rx_local_fault_0_i };
    end

  always_ff @( posedge tx_clk_out_1_i )
    begin
      tx_status_s <= { tx_status_s[0], stat_rx_status_1_i       };
      tx_rfault_s <= { tx_rfault_s[0], stat_rx_remote_fault_1_i };
    end

  assign rx_link_ok = rx_status_s[1] && !rx_lfault_s[1];
  assign tx_link_ok = tx_status_s[1] && !tx_rfault_s[1];

  always_ff @( posedge dclk_i )
    begin
      if( sys_reset_i )
        begin
          rx_link_s    <= 2'b0;
          tx_link_s    <= 2'b0;
          rx_link_ok_o <= 1'b0;
          tx_link_ok_o <= 1'b0;
        end
      else
        begin
          rx_link_s    <= { rx_link_s[0], rx_link_ok };
          tx_link_s    <= { tx_link_s[0], tx_link_ok };
          rx_link_ok_o <= rx_link_s[1];
          tx_link_ok_o <= tx_link_s[1];
        end
    end

  assign rx_word = '{ user: rx_axis_tuser_0_i,
                      last: rx_axis_tlast_0_i,
                      keep: rx_axis_tkeep_0_i,
                      data: rx_axis_tdata_0_i };

  always_ff @( posedge rx_clk_out_0_i )
    begin
      rx_word_reg <= rx_word;
      link_reg    <= rx_link_ok;
    end

  always_ff @( posedge rx_clk_out_0_i )
    begin
      if( wr_rst )
        valid_reg <= 1'b0;
      else
        valid_reg <= rx_axis_tvalid_0_i;
    end

  assign rd_cnt_bin_wr  = gray2bin( rd_cnt_gray_s2 );
  assign inflight       = wr_cnt_bin - rd_cnt_bin_wr;

  assign ignore         = ( LINK_CONTROL != 0 ) && ( !link_reg );
  assign abort          = ignore && ( state == ACC_S );
  assign space_ok       = ( int'( fifo_wrusedw ) <= SPACE_LIMIT ) && ( !fifo_full ) && ( int'( inflight ) <= FRAMES - 2 );

  assign accept_beat    = valid_reg && ( !ignore ) && ( ( state == ACC_S ) || ( ( state == IDLE_S ) && space_ok ) );

  assign truncated      = accept_beat && ( !rx_word_reg.last ) && ( int'( beat_cnt ) + 1 == MAX_BEATS );
  assign last_word      = rx_word_reg.last || truncated;

  assign err_word       = abort || ( rx_word_reg.last && rx_word_reg.user ) || truncated;

  assign wr_word        = '{ user: err_word,
                             last: last_word,
                             keep: rx_word_reg.keep,
                             data: rx_word_reg.data };
  assign fifo_wdata     = ( abort ) ? ( ABORT_WORD ) : ( wr_word );
  assign fifo_wrreq     = accept_beat || abort;

  assign frame_done     = ( accept_beat && last_word ) || abort;
  assign drop_new_frame = valid_reg && ( !ignore ) && ( state == IDLE_S ) && ( !accept_beat );

  always_ff @( posedge rx_clk_out_0_i )
    begin
      if( wr_rst )
        state <= IDLE_S;
      else
        state <= next_state;
    end

  always_comb
    begin
      next_state = state;

      if( ignore )
        begin
          next_state = IDLE_S;
        end
      else
        if( valid_reg )
          begin
            case( state )
              IDLE_S:
                begin
                  if( accept_beat )
                    begin
                      if( last_word )
                        next_state = ( rx_word_reg.last ) ? ( IDLE_S ) : ( DROP_S );
                      else
                        next_state = ACC_S;
                    end
                  else
                    if( !rx_word_reg.last )
                      next_state = DROP_S;
                end

              ACC_S:
                begin
                  if( last_word )
                    next_state = ( rx_word_reg.last ) ? ( IDLE_S ) : ( DROP_S );
                end

              DROP_S:
                begin
                  if( rx_word_reg.last )
                    next_state = IDLE_S;
                end

              default:
                begin
                  next_state = IDLE_S;
                end
            endcase
          end
    end

  always_ff @( posedge rx_clk_out_0_i )
    begin
      if( wr_rst )
        beat_cnt <= '0;
      else
        if( ignore )
          beat_cnt <= '0;
        else
          if( valid_reg )
            begin
              case( state )
                IDLE_S:
                  begin
                    if( accept_beat )
                      begin
                        if( last_word )
                          beat_cnt <= '0;
                        else
                          beat_cnt <= BEAT_W'(1);
                      end
                  end

                ACC_S:
                  begin
                    if( last_word )
                      beat_cnt <= '0;
                    else
                      beat_cnt <= beat_cnt + 1'b1;
                  end

                default:
                  begin
                    beat_cnt <= beat_cnt;
                  end
              endcase
            end
    end

  always_ff @( posedge rx_clk_out_0_i )
    begin
      if( frame_done )
        bad_mem[wr_cnt_bin[FLAG_AWIDTH-1:0]] <= err_word;
    end

  always_ff @( posedge rx_clk_out_0_i )
    begin
      if( wr_rst )
        wr_cnt_bin <= '0;
      else
        if( frame_done )
          wr_cnt_bin <= wr_cnt_bin + 1'b1;
    end

  always_ff @( posedge rx_clk_out_0_i )
    begin
      if( wr_rst )
        done_delay <= '0;
      else
        done_delay <= { done_delay[SYNC_DELAY-2:0], frame_done };
    end

  assign ready_cnt_bin_next = ready_cnt_bin + CWIDTH'( done_delay[SYNC_DELAY-1] );

  always_ff @( posedge rx_clk_out_0_i )
    begin
      if( wr_rst )
        begin
          ready_cnt_bin  <= '0;
          ready_cnt_gray <= '0;
        end
      else
        begin
          ready_cnt_bin  <= ready_cnt_bin_next;
          ready_cnt_gray <= bin2gray( ready_cnt_bin_next );
        end
    end

  always_ff @( posedge rx_clk_out_0_i )
    begin
      if( wr_rst )
        begin
          rd_cnt_gray_s1 <= '0;
          rd_cnt_gray_s2 <= '0;
        end
      else
        begin
          rd_cnt_gray_s1 <= rd_cnt_gray;
          rd_cnt_gray_s2 <= rd_cnt_gray_s1;
        end
    end

  assign ready_cnt_bin_rd = gray2bin( ready_cnt_gray_s2 );
  assign flag_valid       = bad_vld_reg && ( bad_idx_reg == rd_cnt_bin );
  assign go               = ( ready_cnt_bin_rd != rd_cnt_bin ) && flag_valid;

  assign flag_idx         = ( consume && w_last ) ? ( rd_cnt_bin + 1'b1 ) : ( rd_cnt_bin );
  assign flag_pkt_ready   = ( ready_cnt_bin_rd != flag_idx );

  always_ff @( posedge tx_clk_out_1_i )
    begin
      if( rd_rst )
        begin
          ready_cnt_gray_s1 <= '0;
          ready_cnt_gray_s2 <= '0;
        end
      else
        begin
          ready_cnt_gray_s1 <= ready_cnt_gray;
          ready_cnt_gray_s2 <= ready_cnt_gray_s1;
        end
    end

  always_ff @( posedge tx_clk_out_1_i )
    begin
      if( rd_rst )
        begin
          bad_reg     <= 1'b0;
          bad_idx_reg <= '0;
          bad_vld_reg <= 1'b0;
        end
      else
        if( flag_pkt_ready )
          begin
            bad_reg     <= bad_mem[flag_idx[FLAG_AWIDTH-1:0]];
            bad_idx_reg <= flag_idx;
            bad_vld_reg <= 1'b1;
          end
    end

  assign discard_flush = ( LINK_CONTROL != 0 ) && ( !sink_ok_reg );
  assign discard_bad   = ( DROP_BAD_FRAMES != 0 ) && ( bad_reg );

  always_comb
    begin
      if( frame_active )
        discard_now = cur_discard_reg;
      else
        if( pend_reg )
          discard_now = 1'b0;
        else
          discard_now = ( discard_flush || discard_bad );
    end

  assign w_last = fifo_rdata.last;
  assign w_user = fifo_rdata.user;

  assign tx_axis_tdata_1_o  = fifo_rdata.data;
  assign tx_axis_tkeep_1_o  = fifo_rdata.keep;
  assign tx_axis_tlast_1_o  = w_last;
  assign tx_axis_tuser_1_o  = w_last && w_user;
  assign tx_axis_tvalid_1_o = go && ( !discard_now ) && ( !fifo_empty );

  assign fifo_rdreq = go && ( discard_now || tx_axis_tready_1_i );
  assign consume    = fifo_rdreq && ( !fifo_empty );

  always_ff @( posedge tx_clk_out_1_i )
    begin
      if( rd_rst )
        begin
          rd_cnt_bin  <= '0;
          rd_cnt_gray <= '0;
        end
      else
        if( consume && w_last )
          begin
            rd_cnt_bin  <= rd_cnt_bin + 1'b1;
            rd_cnt_gray <= bin2gray( rd_cnt_bin + 1'b1 );
          end
    end

  always_ff @( posedge tx_clk_out_1_i )
    begin
      if( rd_rst )
        sink_ok_reg <= 1'b0;
      else
        sink_ok_reg <= tx_link_ok;
    end

  always_ff @( posedge tx_clk_out_1_i )
    begin
      if( rd_rst )
        pend_reg <= 1'b0;
      else
        pend_reg <= tx_axis_tvalid_1_o && ( !tx_axis_tready_1_i );
    end

  always_ff @( posedge tx_clk_out_1_i )
    begin
      if( rd_rst )
        frame_active <= 1'b0;
      else
        if( consume )
          frame_active <= !w_last;
    end
  
  always_ff @( posedge tx_clk_out_1_i )
    begin
      if( rd_rst )
        cur_discard_reg <= 1'b0;
      else
        if( consume && ( !frame_active ) )
          cur_discard_reg <= discard_now;
    end
  
  /*
  always_ff @( posedge tx_clk_out_1_i )
    begin
      if( rd_rst )
        cur_flush_reg   <= 1'b0;
      else
        if( consume && ( !frame_active ) )
          cur_flush_reg   <= discard_flush;
    end
  */
  
  // Error statistics
  /*
  always_ff @( posedge rx_clk_out_0_i )
    begin
      if( wr_rst )
        dropped_frames_o <= '0;
      else
        if( drop_new_frame )
          dropped_frames_o <= dropped_frames_o + 1'b1;
    end
  always_ff @( posedge rx_clk_out_0_i )
    begin
      if( wr_rst )
        truncated_frames_o <= '0;
      else
        if( truncated )
          truncated_frames_o <= truncated_frames_o + 1'b1;
    end

  always_ff @( posedge rx_clk_out_0_i )
    begin
      if( wr_rst )
        ignored_frames_o <= '0;
      else
        if( ignore && valid_reg && rx_word_reg.last && ( state != ACC_S ) )
          ignored_frames_o <= ignored_frames_o + 1'b1;
    end

  always_ff @( posedge rx_clk_out_0_i )
    begin
      if( wr_rst )
        aborted_frames_o <= '0;
      else
        if( abort )
          aborted_frames_o <= aborted_frames_o + 1'b1;
    end

  always_ff @( posedge rx_clk_out_0_i )
    begin
      if( wr_rst )
        lost_beat_o <= 1'b0;
      else
        if( fifo_wrreq && fifo_full )
          lost_beat_o <= 1'b1;
    end

  always_ff @( posedge tx_clk_out_1_i )
    begin
      if( rd_rst )
        begin
          flushed_frames_o <= '0;
          discarded_bad_o  <= '0;
        end
      else
        if( consume && w_last && discard_now )
          begin
            if( ( frame_active ) ? ( cur_flush_reg ) : ( discard_flush ) )
              flushed_frames_o <= flushed_frames_o + 1'b1;
            else
              discarded_bad_o  <= discarded_bad_o + 1'b1;
          end
    end

  always_ff @( posedge tx_clk_out_1_i )
    begin
      if( rd_rst )
        underrun_o <= 1'b0;
      else
        if( frame_active && ( !cur_discard_reg ) && fifo_empty )
          underrun_o <= 1'b1;
    end
  
  always_ff @( posedge tx_clk_out_1_i )
    begin
      if( rd_rst )
        tx_underflow_o <= 1'b0;
      else
        if( tx_unfout_1_i )
          tx_underflow_o <= 1'b1;
    end
  */
endmodule

