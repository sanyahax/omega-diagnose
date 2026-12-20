#ifndef OpcomUSB_h
#define OpcomUSB_h

#include <stdint.h>

/// Thin C wrapper around the IOKit calls that reach the OP-COM driver extension.
/// Every function returns 0 on success, otherwise the IOKit error code.

/// Opens the driver. Fails with kIOReturnNotFound when no adapter is attached or the driver is off.
int opcom_usb_open(uint32_t *connection);
void opcom_usb_close(uint32_t connection);
int opcom_usb_control(uint32_t connection, uint8_t request, uint16_t value, uint16_t index);
int opcom_usb_send(uint32_t connection, const uint8_t *bytes, uint32_t count);
/// Waits up to timeoutMs; *count is 0 when nothing arrived. The buffer must hold 64 bytes.
int opcom_usb_receive(uint32_t connection, uint32_t timeoutMs, uint8_t *bytes, uint32_t *count);

#endif
