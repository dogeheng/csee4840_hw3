/*
 * Avalon memory-mapped peripheral that generates VGA
 *
 * Stephen A. Edwards
 * Columbia University
 *
 * Register map:
 * 
 * Byte Offset  7 ... 0   Meaning
 *        0    | X[7:0] | Ball center X coordinate, low byte
 *        1    | ..X[8] | Ball center X coordinate, high bits (11-bit total)
 *        2    | Y[7:0] | Ball center Y coordinate, low byte
 *        3    | .Y[8]  | Ball center Y coordinate, high bits (10-bit total)
 *        4    |  Red   | Red component of background color (0-255)
 *        5    | Green  | Green component of background color (0-255)
 *        6    | Blue   | Blue component of background color (0-255)
 */

module vga_ball(input logic        clk,
                input logic        reset,
                input logic [7:0]  writedata,
                input logic        write,
                input logic        chipselect,
                input logic [2:0]  address,

                output logic [7:0] VGA_R, VGA_G, VGA_B,
                output logic       VGA_CLK, VGA_HS, VGA_VS,
                                   VGA_BLANK_n,
                output logic       VGA_SYNC_n);

   logic [10:0]    hcount;
   logic [9:0]     vcount;

   logic [7:0]     background_r, background_g, background_b;
   logic [10:0]    ball_x_next, ball_x_active;
   logic [9:0]     ball_y_next, ball_y_active;
   logic [10:0]    pixel_x, x_left, x_right;
   logic [9:0]     pixel_y, y_top, y_bottom;
   logic           in_ball_x, in_ball_y;
   logic           frame_update;

   localparam [10:0] BALL_HALF_X = 11'd8; // 16x16 ball
   localparam [9:0]  BALL_HALF_Y = 10'd8;
   localparam [9:0]  VACTIVE = 10'd480;
        
   vga_counters counters(.clk50(clk), .*);

   always_ff @(posedge clk)
     if (reset) begin
        background_r <= 8'hf9;
        background_g <= 8'he4;
        background_b <= 8'hb7;
        ball_x_next <= 11'd320;
        ball_y_next <= 10'd240;
        ball_x_active <= 11'd320;
        ball_y_active <= 10'd240;
     end else begin
       if (chipselect && write)
         case (address)
           3'h0 : ball_x_next[7:0] <= writedata;
           3'h1 : ball_x_next[10:8] <= writedata[2:0];
           3'h2 : ball_y_next[7:0] <= writedata;
           3'h3 : ball_y_next[9:8] <= writedata[1:0];
           3'h4 : background_r <= writedata;
           3'h5 : background_g <= writedata;
           3'h6 : background_b <= writedata;
         endcase

       if (frame_update) begin
         // Apply new position only once per frame during vertical blank.
         ball_x_active <= ball_x_next;
         ball_y_active <= ball_y_next;
       end
     end

   always_comb begin
      frame_update = (hcount == 11'd0) && (vcount == VACTIVE);

      pixel_x = hcount[10:1];
      pixel_y = vcount;

      if (ball_x_active > BALL_HALF_X) x_left = ball_x_active - BALL_HALF_X;
      else x_left = 11'd0;
      x_right = ball_x_active + BALL_HALF_X;

      if (ball_y_active > BALL_HALF_Y) y_top = ball_y_active - BALL_HALF_Y;
      else y_top = 10'd0;
      y_bottom = ball_y_active + BALL_HALF_Y;

      in_ball_x = (pixel_x >= x_left) && (pixel_x < x_right);
      in_ball_y = (pixel_y >= y_top) && (pixel_y < y_bottom);
   end

   always_comb begin
      {VGA_R, VGA_G, VGA_B} = {8'h0, 8'h0, 8'h0};
      if (VGA_BLANK_n )
        if (in_ball_x && in_ball_y)
          {VGA_R, VGA_G, VGA_B} = {8'hff, 8'hff, 8'hff};
        else
          {VGA_R, VGA_G, VGA_B} =
             {background_r, background_g, background_b};
   end
               
endmodule

module vga_counters(
 input logic         clk50, reset,
 output logic [10:0] hcount,  // hcount[10:1] is pixel column
 output logic [9:0]  vcount,  // vcount[9:0] is pixel row
 output logic        VGA_CLK, VGA_HS, VGA_VS, VGA_BLANK_n, VGA_SYNC_n);

/*
 * 640 X 480 VGA timing for a 50 MHz clock: one pixel every other cycle
 * 
 * HCOUNT 1599 0             1279       1599 0
 *             _______________              ________
 * ___________|    Video      |____________|  Video
 * 
 * 
 * |SYNC| BP |<-- HACTIVE -->|FP|SYNC| BP |<-- HACTIVE
 *       _______________________      _____________
 * |____|       VGA_HS          |____|
 */
   // Parameters for hcount
   parameter HACTIVE      = 11'd 1280,
             HFRONT_PORCH = 11'd 32,
             HSYNC        = 11'd 192,
             HBACK_PORCH  = 11'd 96,   
             HTOTAL       = HACTIVE + HFRONT_PORCH + HSYNC +
                            HBACK_PORCH; // 1600
   
   // Parameters for vcount
   parameter VACTIVE      = 10'd 480,
             VFRONT_PORCH = 10'd 10,
             VSYNC        = 10'd 2,
             VBACK_PORCH  = 10'd 33,
             VTOTAL       = VACTIVE + VFRONT_PORCH + VSYNC +
                            VBACK_PORCH; // 525

   logic endOfLine;
   
   always_ff @(posedge clk50 or posedge reset)
     if (reset)          hcount <= 0;
     else if (endOfLine) hcount <= 0;
     else                hcount <= hcount + 11'd 1;

   assign endOfLine = hcount == HTOTAL - 1;
       
   logic endOfField;
   
   always_ff @(posedge clk50 or posedge reset)
     if (reset)          vcount <= 0;
     else if (endOfLine)
       if (endOfField)   vcount <= 0;
       else              vcount <= vcount + 10'd 1;

   assign endOfField = vcount == VTOTAL - 1;

   // Horizontal sync: from 0x520 to 0x5DF (0x57F)
   // 101 0010 0000 to 101 1101 1111
   assign VGA_HS = !( (hcount[10:8] == 3'b101) &
                      !(hcount[7:5] == 3'b111));
   assign VGA_VS = !( vcount[9:1] == (VACTIVE + VFRONT_PORCH) / 2);

   assign VGA_SYNC_n = 1'b0; // For putting sync on the green signal; unused
   
   // Horizontal active: 0 to 1279     Vertical active: 0 to 479
   // 101 0000 0000  1280              01 1110 0000  480
   // 110 0011 1111  1599              10 0000 1100  524
   assign VGA_BLANK_n = !( hcount[10] & (hcount[9] | hcount[8]) ) &
                        !( vcount[9] | (vcount[8:5] == 4'b1111) );

   /* VGA_CLK is 25 MHz
    *             __    __    __
    * clk50    __|  |__|  |__|
    *        
    *             _____       __
    * hcount[0]__|     |_____|
    */
   assign VGA_CLK = hcount[0]; // 25 MHz clock: rising edge sensitive
   
endmodule
