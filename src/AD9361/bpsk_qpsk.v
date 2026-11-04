`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2023/08/04 09:33:32
// Design Name: 
// Module Name: AD9361_CFG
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
module bpsk_qpsk
    (
        input                                     i_clk                         ,
        input                                     i_rst                         ,
               
        output      reg       [11  : 0]           o_dac_i                       ,
        output      reg       [11  : 0]           o_dac_q
    );

    wire        wr_en ;
    //generate qpsk or bpsk  
	reg[7:0]      cnt;
	always@(posedge i_clk)
	begin
	    if(i_rst)begin 
		    cnt  <= 8'd0;
		end else if(wr_en)begin
            cnt  <= cnt + 1'b1;
		end 
	end 
   
    //inst fifo 
    wire        full  ;
    wire        empty ;
    wire        rd_en ;

    wire[7:0]   din   ;
    wire[1:0]   dout  ;
    assign wr_en  = ~full;
    assign din    =  cnt ;
    qpsk_bpsk_buffer qpsk_bpsk_buffer_inst (
      .clk         (    i_clk    ),      // input wire clk
      .srst        (    i_rst    ),    // input wire srst
      .din         (    din      ),      // input wire [7 : 0] din
      .wr_en       (    wr_en    ),  // input wire wr_en
      .rd_en       (    rd_en    ),  // input wire rd_en
      .dout        (    dout     ),    // output wire [1 : 0] dout
      .full        (    full     ),    // output wire full
      .empty       (    empty    )  // output wire empty
    );

    reg[3:0]     rsamp_cnt;
    
	always@(posedge i_clk)
	begin
	    if(i_rst)begin 
		    rsamp_cnt  <= 4'd0;
		end else begin
            rsamp_cnt  <= rsamp_cnt + 1'b1;
		end 
	end 
	
	assign  rd_en = (&rsamp_cnt)? (~empty): 1'b0;
	
	reg          reg_rd_en;
	reg[1:0]     reg_rd_data;
    
	always@(posedge i_clk)
	begin
	    if(i_rst)begin 
		    reg_rd_en    <= 1'b0;
		    reg_rd_data  <= 2'b00;
		end else if(rd_en)begin
		    reg_rd_en    <= 1'b1;
		    reg_rd_data  <= dout;
		end else begin 
		    reg_rd_en    <= 1'b0;
		    reg_rd_data  <= 2'b00;
		end 
	end 	
	
	reg           qpsk_en;
	reg[11:0]     qpsk_data_i;
	reg[11:0]     qpsk_data_q;
    	
	always@(posedge i_clk)
	begin
	    if(i_rst)begin 
		    qpsk_en      <= 1'b0;
		    qpsk_data_i  <= 12'd0;
		    qpsk_data_q  <= 12'd0;
		end else if(reg_rd_en)begin
		    qpsk_en    <= 1'b1;
		    case(reg_rd_data)
			2'b00:   begin   qpsk_data_i <= 12'b100000000001  ;   qpsk_data_q <=   12'd0            ;      end
			2'b10:   begin   qpsk_data_i <= 12'd0             ;   qpsk_data_q <=   12'b100000000001 ;      end
			2'b01:   begin   qpsk_data_i <= 12'd0             ;   qpsk_data_q <=   12'b011111111111 ;      end
			2'b11:   begin   qpsk_data_i <= 12'b011111111111  ;   qpsk_data_q <=   12'd0            ;      end
			default: begin   qpsk_data_i <= 12'd0             ;   qpsk_data_q <=   12'd0            ;      end 
			endcase
		end else begin 
		    qpsk_en      <= 1'b0;
		    qpsk_data_i  <= 12'd0;
		    qpsk_data_q  <= 12'd0;
		end 
	end 	
	
//	{{4{qpsk_data_i[11]},qpsk_data_i,{4{qpsk_data_q[11]},qpsk_data_q}}
wire[63:0]         m_axis_data_tdata;
wire               m_axis_data_tvalid;
wire               s_axis_data_tready;
fir_compiler_rscos  fir_compiler_rscos_inst 
(
  .aclk                (i_clk                    ),                              // input wire aclk
  .s_axis_data_tvalid  (1'b1                     ),  // input wire s_axis_data_tvalid
  .s_axis_data_tready  (s_axis_data_tready       ),  // output wire s_axis_data_tready
  .s_axis_data_tdata   ({{4{qpsk_data_i[11]}},qpsk_data_i,{4{qpsk_data_q[11]}},qpsk_data_q}),    // input wire [31 : 0] s_axis_data_tdata
  .m_axis_data_tvalid  (m_axis_data_tvalid       ),  // output wire m_axis_data_tvalid
  .m_axis_data_tdata   (m_axis_data_tdata        )    // output wire [63 : 0] m_axis_data_tdata
);	

	always@(posedge i_clk)
	begin
	    if(i_rst)begin 
		    o_dac_i    <= 12'd0;
		    o_dac_q    <= 12'd0;
		end else begin 
		    o_dac_i    <= {m_axis_data_tdata[31],m_axis_data_tdata[24:14]};
		    o_dac_q    <= {m_axis_data_tdata[63],m_axis_data_tdata[56:46]};
		end 
	end 


endmodule
