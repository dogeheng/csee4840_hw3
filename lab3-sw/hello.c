/*
 * Userspace program that communicates with the vga_ball device driver
 * through ioctls
 *
 * Stephen A. Edwards
 * Columbia University
 */

#include <stdio.h>
#include "vga_ball.h"
#include <sys/ioctl.h>
#include <sys/types.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <string.h>
#include <unistd.h>

int vga_ball_fd;

/* Read and print the current ball position */
void print_ball_pos(void)
{
  vga_ball_arg_t vla;

  if (ioctl(vga_ball_fd, VGA_BALL_READ_POS, &vla)) {
    perror("ioctl(VGA_BALL_READ_POS) failed");
    return;
  }
  printf("position: x=%u y=%u\n", vla.pos.x, vla.pos.y);
}

/* Set the ball position */
void set_ball_pos(unsigned short x, unsigned short y)
{
  vga_ball_arg_t vla;
  vla.pos.x = x;
  vla.pos.y = y;
  if (ioctl(vga_ball_fd, VGA_BALL_WRITE_POS, &vla)) {
    perror("ioctl(VGA_BALL_WRITE_POS) failed");
  }
}

int main()
{
  int x = 320, y = 240;
  int vx = 3, vy = 2;
  const int radius = 8;
  const int min_x = radius;
  const int max_x = 639 - radius;
  const int min_y = radius;
  const int max_y = 479 - radius;
  static const char filename[] = "/dev/vga_ball";

  printf("VGA ball Userspace program started\n");

  if ( (vga_ball_fd = open(filename, O_RDWR)) == -1) {
    fprintf(stderr, "could not open %s\n", filename);
    return -1;
  }

  print_ball_pos();

  while (1) {
    x += vx;
    y += vy;

    if (x <= min_x || x >= max_x) {
      vx = -vx;
      x += vx;
    }
    if (y <= min_y || y >= max_y) {
      vy = -vy;
      y += vy;
    }

    set_ball_pos((unsigned short) x, (unsigned short) y);
    usleep(10000);
  }
}
