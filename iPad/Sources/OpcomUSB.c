#include "OpcomUSB.h"

#include <string.h>
#include <mach/mach.h>
#include <IOKit/IOKitLib.h>

int opcom_usb_open(uint32_t *connection)
{
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceNameMatching("OpcomDriver"));
    if (service == IO_OBJECT_NULL) return kIOReturnNotFound;
    io_connect_t port = IO_OBJECT_NULL;
    kern_return_t ret = IOServiceOpen(service, mach_task_self(), 0, &port);
    IOObjectRelease(service);
    if (ret != KERN_SUCCESS) return ret;
    *connection = port;
    return 0;
}

void opcom_usb_close(uint32_t connection)
{
    IOServiceClose(connection);
}

int opcom_usb_control(uint32_t connection, uint8_t request, uint16_t value, uint16_t index)
{
    const uint64_t input[3] = { request, value, index };
    return IOConnectCallScalarMethod(connection, 0, input, 3, NULL, NULL);
}

int opcom_usb_send(uint32_t connection, const uint8_t *bytes, uint32_t count)
{
    return IOConnectCallStructMethod(connection, 1, bytes, count, NULL, NULL);
}

int opcom_usb_receive(uint32_t connection, uint32_t timeoutMs, uint8_t *bytes, uint32_t *count)
{
    const uint64_t input[1] = { timeoutMs };
    uint8_t reply[64] = { 0 };
    size_t size = sizeof(reply);
    *count = 0;
    kern_return_t ret = IOConnectCallMethod(connection, 2, input, 1, NULL, 0, NULL, NULL, reply, &size);
    if (ret != KERN_SUCCESS) return ret;
    uint32_t got = reply[0];
    if (got > 63) got = 63;
    memcpy(bytes, reply + 1, got);
    *count = got;
    return 0;
}
