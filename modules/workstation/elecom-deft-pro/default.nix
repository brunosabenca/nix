{ ... }:
{
  # ELECOM DEFT Pro trackball (056e:0132): remap the rightmost top button
  # (HID button 7, sent as BTN_BACK) to middle click.
  services.udev.extraHwdb = ''
    evdev:input:b0003v056Ep0132*
     KEYBOARD_KEY_90007=btn_middle
  '';
}
