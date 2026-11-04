`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2020/10/26 15:26:24
// Design Name: 
// Module Name: frame_req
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


module frame_resp(
	input 	wire				 i_clk_125M				,	//
	input 	wire				 i_clk_10M				,	//
	input	wire				 i_rst					,   //
	
	input   wire                 i_per_rst              ,
	//rx  ad  data 		
    // input   wire   [7:0]         i_DANID                ,	
    input	wire				 i_req_valid		    ,	//
    input	wire	[7:0]		 i_req_data				,	//
    //rx  fpga parameter 					 
	input   wire   [7:0]         i_frm_len               ,  //除帧头和帧尾的长度
    input   wire   [7:0]         i_frm_dat1              ,
    input   wire   [7:0]         i_frm_dat2              ,
    input   wire   [7:0]         i_frm_dat3              ,
    input   wire   [7:0]         i_frm_dat4              ,
    input   wire   [7:0]         i_frm_dat5              ,
    input   wire   [7:0]         i_frm_dat6              ,
    input   wire   [7:0]         i_frm_dat7              ,
    input   wire   [7:0]         i_frm_dat8              ,
    input   wire   [7:0]         i_frm_dat9              ,
	input   wire   [7:0]         i_cmd_type              ,
    input	wire				 i_frame_en   		     ,	//一帧正确接收完成
	//tx to rs422
	output  wire                 o_frame_done            ,
	output  reg                  o_data_en               ,
	output  reg   [7:0]          o_data                  

    );
	
/***********************************************************************************************************************
*
*                                    无线数据校验
*
***********************************************************************************************************************/	

    wire                s_passdata_en ;
	wire   [7:0]        s_passdata    ;
    wire 		        s_pass_rdy    ;//透传包读取开始	

ad_frm_bypass ad_frm_bypass_inst(
	.i_clk_125M				    (i_clk_125M		     ),	
	.i_clk_10M				    (i_clk_10M		     ),	
	.i_rst					    (i_rst			     ),
	
	//.i_DANID					(i_DANID             ),						     
    .i_req_valid				(i_req_valid	     ),	//
    .i_req_data				    (i_req_data   	     ),	//

    .o_frame_done               (o_frame_done        ),
    .i_passdata_en              (s_passdata_en       ),
	.o_passdata                 (s_passdata          ),
    .o_pass_rdy       		    (s_pass_rdy          )	//透传包读取开始

    );
	
/***********************************************************************************************************************
*
*                                    参数数据回复产生
*
***********************************************************************************************************************/	

    wire                 par_data_en      ;
	wire   [7:0]         par_data         ;
    wire                 par_data_rdy     ;
	
frame_resp_par frame_resp_par_inst(
	// .i_clk_125M				    (i_clk_125M		),	
	.i_clk_10M				    (i_clk_10M		),	
	.i_rst					    (i_rst			),

	.i_frm_len                  (i_frm_len      ) ,  //除帧头和帧尾的长度
    .i_frm_dat1                 (i_frm_dat1     ) ,
    .i_frm_dat2                 (i_frm_dat2     ) ,
    .i_frm_dat3                 (i_frm_dat3     ) ,
    .i_frm_dat4                 (i_frm_dat4     ) ,
    .i_frm_dat5                 (i_frm_dat5     ) ,
    .i_frm_dat6                 (i_frm_dat6     ) ,
    .i_frm_dat7                 (i_frm_dat7     ) ,
    .i_frm_dat8                 (i_frm_dat8     ) ,
    .i_frm_dat9                 (i_frm_dat9     ) ,
	.i_cmd_type                 (i_cmd_type     ) ,
    .i_frame_en   		        (i_frame_en     ) ,	//一帧正确接收完成
							 
    .i_data_en                  (par_data_en    ),
	.o_data                     (par_data       ),
    .o_data_rdy                 (par_data_rdy   )
    );	
	
/***********************************************************************************************************************
*
*                                    弹载数据链在线监测包
*
***********************************************************************************************************************/	
wire                per_pak_data_en        ;
wire   [7:0]        per_pak_data           ;
wire 		        per_pak_rdy       	;

m_per_pak m_per_pak
(
	.i_clk		             (i_clk_125M               ),
	.i_rst					 (i_rst|i_per_rst       ),
    .i_dm_frm_done           (o_frame_done          ),

    .i_pak_data_en           (per_pak_data_en       ),
    .o_pak_data              (per_pak_data          ),
    .o_pak_rdy       	 	 (per_pak_rdy           )	//透传包读取开始

    );

	
//透传数据和参数数据选择，透传数据优先于参数	
reg[2:0]      rd_st;
wire          data_en;
wire[7:0]     data;

always@(posedge i_clk_10M)	
begin 
    if(i_rst)begin 
	    rd_st  <= 3'd0;
	end else begin 
	    case(rd_st)
		3'd0: begin 
		          if(s_pass_rdy)begin       //pass prior to par
				      rd_st <= 3'd1;
				  end else if(par_data_rdy)begin 
				      rd_st <= 3'd2; 
				  end else if(per_pak_rdy)begin 
				      rd_st <= 3'd3; 
				  end else begin 
				      rd_st <= rd_st;
				  end 
		      end 
		3'd1: begin 
		          if(~s_pass_rdy)
				      rd_st <= 3'd0;
				  else 
				      rd_st  <= rd_st;
		      end 
		3'd2: begin 
		          if(~par_data_rdy)
				      rd_st <= 3'd0;
				  else 
				      rd_st  <= rd_st;
		      end 
		3'd3: begin 
		          if(~per_pak_rdy)
				      rd_st <= 3'd0;
				  else 
				      rd_st  <= rd_st;
		      end 
        default: begin 
		           rd_st  <= 3'd0;
              end 		
	    endcase 
	end 
end
	
	
assign  data              = (rd_st==3'd1)? s_passdata	:((rd_st==3'd2)? par_data : per_pak_data);
assign  s_passdata_en     = (rd_st==3'd1 && s_pass_rdy)?  1'b1	:1'b0;
assign  par_data_en       = (rd_st==3'd2 && par_data_rdy)?  1'b1	:1'b0;
assign  per_pak_data_en   = (rd_st==3'd3 && per_pak_rdy)?  1'b1	:1'b0;
	
always@(posedge i_clk_10M)	
begin 
    if(i_rst)begin 
	    o_data_en  <= 1'b0;
		o_data     <= 8'd0;
	end else begin
	     o_data  <= data;
	    if(s_passdata_en|par_data_en|per_pak_data_en)
		    o_data_en  <= 1'b1;
		else 
		    o_data_en  <= 1'b0;
    end  
end	

endmodule
