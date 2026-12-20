#include <os/log.h>
#include <time.h>
#include <string.h>
#include <DriverKit/IOLib.h>
#include <DriverKit/IOUserClient.h>
#include <DriverKit/IOBufferMemoryDescriptor.h>
#include <USBDriverKit/IOUSBHostInterface.h>
#include <USBDriverKit/IOUSBHostPipe.h>

#include "OpcomDriver.h"

// The FT232R has one interface with a fixed pair of bulk endpoints.
static const uint8_t kEndpointIn = 0x81;
static const uint8_t kEndpointOut = 0x02;
static const uint32_t kPacketSize = 64;
// Every packet from the chip starts with two modem status bytes.
static const uint32_t kStatusBytes = 2;
static const uint8_t kVendorOut = 0x40;

struct OpcomDriver_IVars
{
    IOUSBHostInterface * interface;
    IOUSBHostPipe * inPipe;
    IOUSBHostPipe * outPipe;
    IOBufferMemoryDescriptor * inBuffer;
    IOBufferMemoryDescriptor * outBuffer;
    bool open;
};

bool OpcomDriver::init()
{
    if (!super::init()) return false;
    ivars = IONewZero(OpcomDriver_IVars, 1);
    return ivars != nullptr;
}

void OpcomDriver::free()
{
    if (ivars) {
        OSSafeReleaseNULL(ivars->inBuffer);
        OSSafeReleaseNULL(ivars->outBuffer);
        OSSafeReleaseNULL(ivars->inPipe);
        OSSafeReleaseNULL(ivars->outPipe);
        OSSafeReleaseNULL(ivars->interface);
        IOSafeDeleteNULL(ivars, OpcomDriver_IVars, 1);
    }
    super::free();
}

kern_return_t IMPL(OpcomDriver, Start)
{
    kern_return_t ret = Start(provider, SUPERDISPATCH);
    if (ret != kIOReturnSuccess) return ret;

    ivars->interface = OSDynamicCast(IOUSBHostInterface, provider);
    if (!ivars->interface) return kIOReturnNoDevice;
    ivars->interface->retain();

    ret = ivars->interface->Open(this, 0, nullptr);
    if (ret != kIOReturnSuccess) return ret;
    ivars->open = true;

    ret = ivars->interface->CopyPipe(kEndpointIn, &ivars->inPipe);
    if (ret == kIOReturnSuccess) ret = ivars->interface->CopyPipe(kEndpointOut, &ivars->outPipe);
    if (ret == kIOReturnSuccess) ret = ivars->interface->CreateIOBuffer(kIOMemoryDirectionIn, kPacketSize, &ivars->inBuffer);
    if (ret == kIOReturnSuccess) ret = ivars->interface->CreateIOBuffer(kIOMemoryDirectionOut, kPacketSize, &ivars->outBuffer);
    if (ret != kIOReturnSuccess) {
        os_log(OS_LOG_DEFAULT, "OpcomDriver: setup failed 0x%x", ret);
        return ret;
    }

    os_log(OS_LOG_DEFAULT, "OpcomDriver: adapter ready");
    return RegisterService();
}

kern_return_t IMPL(OpcomDriver, Stop)
{
    if (ivars->open) {
        ivars->interface->Close(this, 0);
        ivars->open = false;
    }
    return Stop(provider, SUPERDISPATCH);
}

kern_return_t IMPL(OpcomDriver, NewUserClient)
{
    IOService * client = nullptr;
    kern_return_t ret = Create(this, "UserClientProperties", &client);
    if (ret != kIOReturnSuccess) return ret;
    *userClient = OSDynamicCast(IOUserClient, client);
    if (!*userClient) {
        client->release();
        return kIOReturnError;
    }
    return kIOReturnSuccess;
}

kern_return_t OpcomDriver::Control(uint8_t request, uint16_t value, uint16_t index)
{
    if (!ivars->open) return kIOReturnNotOpen;
    uint16_t transferred = 0;
    return ivars->interface->DeviceRequest(kVendorOut, request, value, index, 0, nullptr, &transferred, 1000);
}

kern_return_t OpcomDriver::Send(const uint8_t * bytes, uint32_t count)
{
    if (!ivars->open) return kIOReturnNotOpen;
    IOAddressSegment range = {};
    kern_return_t ret = ivars->outBuffer->GetAddressRange(&range);
    if (ret != kIOReturnSuccess) return ret;

    uint32_t offset = 0;
    while (offset < count) {
        uint32_t chunk = count - offset;
        if (chunk > kPacketSize) chunk = kPacketSize;
        memcpy(reinterpret_cast<void *>(range.address), bytes + offset, chunk);
        uint32_t done = 0;
        ret = ivars->outPipe->IO(ivars->outBuffer, chunk, &done, 1000);
        if (ret != kIOReturnSuccess) return ret;
        if (done == 0) return kIOReturnUnderrun;
        offset += done;
    }
    return kIOReturnSuccess;
}

kern_return_t OpcomDriver::Receive(uint8_t * bytes, uint32_t capacity, uint32_t timeoutMs, uint32_t * count)
{
    *count = 0;
    if (!ivars->open) return kIOReturnNotOpen;
    IOAddressSegment range = {};
    kern_return_t ret = ivars->inBuffer->GetAddressRange(&range);
    if (ret != kIOReturnSuccess) return ret;

    const uint64_t deadline = clock_gettime_nsec_np(CLOCK_UPTIME_RAW) + uint64_t(timeoutMs) * 1000000ull;
    for (;;) {
        // The chip answers at least once per latency period, with status bytes only when idle.
        uint32_t got = 0;
        ret = ivars->inPipe->IO(ivars->inBuffer, kPacketSize, &got, 50);
        if (ret != kIOReturnSuccess && ret != kIOReturnTimeout) return ret;
        if (got > kStatusBytes) {
            uint32_t payload = got - kStatusBytes;
            if (payload > capacity) payload = capacity;
            memcpy(bytes, reinterpret_cast<const uint8_t *>(range.address) + kStatusBytes, payload);
            *count = payload;
            return kIOReturnSuccess;
        }
        if (clock_gettime_nsec_np(CLOCK_UPTIME_RAW) >= deadline) return kIOReturnSuccess;
    }
}
