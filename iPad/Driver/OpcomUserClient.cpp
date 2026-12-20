#include <os/log.h>
#include <DriverKit/IOLib.h>
#include <DriverKit/OSData.h>

#include "OpcomDriver.h"
#include "OpcomUserClient.h"

enum {
    kSelectorControl = 0,   // scalars: request, value, index
    kSelectorSend = 1,      // structure in: the bytes
    kSelectorReceive = 2,   // scalar: timeout in ms; structure out: count byte + data
};

// One received USB packet carries at most 62 data bytes.
static const uint32_t kReplySize = 64;

struct OpcomUserClient_IVars
{
    OpcomDriver * driver;
};

bool OpcomUserClient::init()
{
    if (!super::init()) return false;
    ivars = IONewZero(OpcomUserClient_IVars, 1);
    return ivars != nullptr;
}

void OpcomUserClient::free()
{
    if (ivars) {
        OSSafeReleaseNULL(ivars->driver);
        IOSafeDeleteNULL(ivars, OpcomUserClient_IVars, 1);
    }
    super::free();
}

kern_return_t IMPL(OpcomUserClient, Start)
{
    kern_return_t ret = Start(provider, SUPERDISPATCH);
    if (ret != kIOReturnSuccess) return ret;
    ivars->driver = OSDynamicCast(OpcomDriver, provider);
    if (!ivars->driver) return kIOReturnNoDevice;
    ivars->driver->retain();
    return kIOReturnSuccess;
}

kern_return_t IMPL(OpcomUserClient, Stop)
{
    return Stop(provider, SUPERDISPATCH);
}

kern_return_t OpcomUserClient::ExternalMethod(uint64_t selector,
                                              IOUserClientMethodArguments * arguments,
                                              const IOUserClientMethodDispatch * dispatch,
                                              OSObject * target,
                                              void * reference)
{
    if (!ivars->driver) return kIOReturnNotAttached;

    switch (selector) {
    case kSelectorControl:
        if (arguments->scalarInputCount != 3) return kIOReturnBadArgument;
        return ivars->driver->Control(uint8_t(arguments->scalarInput[0]),
                                      uint16_t(arguments->scalarInput[1]),
                                      uint16_t(arguments->scalarInput[2]));

    case kSelectorSend: {
        OSData * input = arguments->structureInput;
        if (!input || input->getLength() == 0) return kIOReturnBadArgument;
        return ivars->driver->Send(static_cast<const uint8_t *>(input->getBytesNoCopy()),
                                   uint32_t(input->getLength()));
    }

    case kSelectorReceive: {
        if (arguments->scalarInputCount != 1) return kIOReturnBadArgument;
        if (arguments->structureOutputMaximumSize < kReplySize) return kIOReturnNoSpace;
        uint8_t reply[kReplySize] = {};
        uint32_t count = 0;
        kern_return_t ret = ivars->driver->Receive(reply + 1, kReplySize - 1,
                                                   uint32_t(arguments->scalarInput[0]), &count);
        if (ret != kIOReturnSuccess) return ret;
        reply[0] = uint8_t(count);
        arguments->structureOutput = OSData::withBytes(reply, kReplySize);
        return arguments->structureOutput ? kIOReturnSuccess : kIOReturnNoMemory;
    }

    default:
        return kIOReturnUnsupported;
    }
}
