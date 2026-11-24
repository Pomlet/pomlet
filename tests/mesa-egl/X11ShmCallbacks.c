#include "src/egl/drivers/dri2/platform_x11.c"

static bool check_partial_image(struct dri2_egl_surface *surface,
                                int x, int y, const uint32_t *expected,
                                unsigned expected_stride)
{
   unsigned char pixels[3 * 52];
   memset(pixels, 0xa5, sizeof(pixels));
   swrastGetImage2(NULL, x, y, 7, 3, 52, (char *)pixels, surface);

   for (unsigned row = 0; row < 3; row++) {
      for (unsigned column = 0; column < 7; column++) {
         uint32_t actual;
         memcpy(&actual, pixels + row * 52 + column * 4, 4);
         if ((actual & 0xffffff) != expected[row * expected_stride + column])
            return false;
      }
      for (unsigned byte = 28; byte < 52; byte++) {
         if (pixels[row * 52 + byte] != 0xa5)
            return false;
      }
   }
   return true;
}

int main(void)
{
   int screen_index = 0;
   xcb_connection_t *connection = xcb_connect(NULL, &screen_index);
   if (xcb_connection_has_error(connection))
      return 21;
   xcb_screen_iterator_t screens = xcb_setup_roots_iterator(xcb_get_setup(connection));
   while (screen_index-- > 0)
      xcb_screen_next(&screens);
   xcb_screen_t *screen = screens.data;
   xcb_window_t window = xcb_generate_id(connection);
   uint32_t background = 0;
   xcb_create_window(connection, screen->root_depth, window, screen->root,
                     0, 0, 40, 32, 0, XCB_WINDOW_CLASS_INPUT_OUTPUT,
                     screen->root_visual, XCB_CW_BACK_PIXEL, &background);
   xcb_map_window(connection, window);
   xcb_flush(connection);

   struct dri2_egl_display driver_display = {0};
   driver_display.conn = connection;
   driver_display.screen = screen;
   p_atomic_set(&driver_display.swrast_shm_failed, false);
   _EGLDisplay display = {0};
   display.DriverData = &driver_display;
   struct dri2_egl_surface surface = {0};
   surface.base.Resource.Display = &display;
   surface.base.Width = 40;
   surface.base.Height = 32;
   surface.drawable = window;
   surface.depth = screen->root_depth;
   swrastCreateDrawable(&driver_display, &surface);
   if (surface.bytes_per_pixel != 4)
      return 22;

   /* The legacy offset already includes the source origin. */
   unsigned char source[20 + 3 * 44];
   memset(source, 0xa5, sizeof(source));
   uint32_t expected[3 * 7];
   for (unsigned row = 0; row < 3; row++) {
      for (unsigned column = 0; column < 7; column++) {
         uint32_t color = ((column + 1) * 17 << 16) |
                          ((row + 1) * 31 << 8) |
                          ((column + row + 1) * 13);
         expected[row * 7 + column] = color;
         memcpy(source + 20 + row * 44 + column * 4, &color, 4);
      }
   }

   /* -1 guarantees a rejected server attach without relying on IPC ID reuse. */
   swrastPutImageShm(NULL, __DRI_SWRAST_IMAGE_OP_SWAP,
                     3, 5, 7, 3, 44, -1, (char *)source, 20, &surface);
   if (!p_atomic_read(&driver_display.swrast_shm_failed) ||
       !check_partial_image(&surface, 3, 5, expected, 7))
      return 23;

   swrastPutImageShm(NULL, __DRI_SWRAST_IMAGE_OP_SWAP,
                     11, 15, 7, 3, 44, -1, (char *)source, 20, &surface);
   if (!check_partial_image(&surface, 11, 15, expected, 7))
      return 24;

   p_atomic_set(&driver_display.swrast_shm_failed, false);
   if (swrastGetImageShm2(NULL, 3, 5, 7, 3, -1, &surface) ||
       !p_atomic_read(&driver_display.swrast_shm_failed))
      return 25;
   if (swrastGetImageShm2(NULL, 3, 5, 7, 3, -1, &surface) ||
       !check_partial_image(&surface, 3, 5, expected, 7))
      return 26;

   xcb_get_image_cookie_t cookie = xcb_get_image(connection, XCB_IMAGE_FORMAT_Z_PIXMAP,
                                                 window, 0, 0, 1, 1, ~0);
   xcb_get_image_reply_t *reply = xcb_get_image_reply(connection, cookie, NULL);
   uint32_t untouched = ~0;
   if (reply != NULL)
      memcpy(&untouched, xcb_get_image_data(reply), 4);
   free(reply);
   if ((untouched & 0xffffff) != 0)
      return 27;

   xcb_free_gc(connection, surface.gc);
   xcb_free_gc(connection, surface.swapgc);
   xcb_destroy_window(connection, window);
   xcb_flush(connection);
   xcb_disconnect(connection);
   fputs("X11 SHM OFFSET STRIDE GET/PUT FALLBACK PASS\n", stderr);
   return 0;
}
