// NicxPlayer hardware tiers and caps (include/veyra/ui/HardwareProfile.h). No Qt/Windows.
#include "veyra/ui/HardwareProfile.h"
#include <cstdio>
using namespace veyra::ui::hardware;
constexpr uint64_t GB=1024ull*1024*1024;
int fails=0;
#define CHECK(x) do{if(!(x)){std::printf("FAIL %s:%d %s\n",__FILE__,__LINE__,#x);++fails;}}while(0)
Tier T(uint32_t v,const wchar_t* n,uint64_t gb){return tierFor(parseGpu(v,n,gb*GB));}
int main(){
  static_assert(parseGpu(0x10DE,L"NVIDIA GeForce RTX 4070 Ti SUPER",16*GB).series==40);
  static_assert(parseGpu(0x10DE,L"NVIDIA GeForce RTX 4070 Ti SUPER",16*GB).modelClass==70);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 5090",32)==Tier::Ultra);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 5070",12)==Tier::High);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 5060",8)==Tier::Mid);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 4090",24)==Tier::Ultra);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 4070",12)==Tier::High);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 4060 Ti",8)==Tier::Mid);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 4060",8)==Tier::Mid);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 3080",10)==Tier::High);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 3060",12)==Tier::Entry);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 2080 Ti",11)==Tier::Mid);
  CHECK(T(0x10DE,L"NVIDIA GeForce GTX 1660",6)==Tier::Entry);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 4090 Laptop GPU",16)==Tier::High);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 4060 Laptop GPU",8)==Tier::Entry);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 5080",16)==Tier::Ultra);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 5070 Ti",16)==Tier::High);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 4070",8)==Tier::High); // 8GB caps at High (no-op)
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 4090",10)==Tier::High); // <12 caps Ultra->High
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 5090",4)==Tier::Entry);
  CHECK(T(0x1002,L"AMD Radeon RX 9070 XT",16)==Tier::High);
  CHECK(T(0x1002,L"AMD Radeon RX 9060 XT",16)==Tier::Mid);
  CHECK(T(0x1002,L"AMD Radeon RX 7900 XTX",24)==Tier::High);
  CHECK(T(0x1002,L"AMD Radeon RX 7600",8)==Tier::Entry);
  CHECK(T(0x1002,L"AMD Radeon RX 6800 XT",16)==Tier::Mid);
  CHECK(T(0x8086,L"Intel(R) Arc(TM) B580 Graphics",12)==Tier::Entry);
  CHECK(T(0,L"",0)==Tier::Entry);
  CHECK(T(0x10DE,L"NVIDIA GeForce RTX 6080",24)==Tier::Ultra); // future series
  auto e=limitsFor(Tier::Entry),m=limitsFor(Tier::Mid),h=limitsFor(Tier::High),u=limitsFor(Tier::Ultra);
  CHECK(e.srTargetAllowed(1)&&!e.srTargetAllowed(2));
  CHECK(m.srTargetAllowed(2)&&!m.srTargetAllowed(4)&&!m.srTargetAllowed(3));
  CHECK(u.srTargetAllowed(3));
  CHECK(e.clampSrTarget(3)==1&&m.clampSrTarget(3)==2&&h.clampSrTarget(6)==2&&u.clampSrTarget(3)==3);
  CHECK(e.vfgQualityAllowed(0)&&!e.vfgQualityAllowed(5)&&!e.vfgQualityAllowed(2));
  CHECK(m.vfgQualityAllowed(1)&&m.vfgQualityAllowed(5)&&!m.vfgQualityAllowed(4));
  CHECK(h.vfgQualityAllowed(4)&&!h.vfgQualityAllowed(3)&&!h.vfgQualityAllowed(2));
  CHECK(u.vfgQualityAllowed(2));
  CHECK(e.clampVfgQuality(2)==0&&m.clampVfgQuality(2)==1&&h.clampVfgQuality(2)==4&&m.clampVfgQuality(5)==5);
  CHECK(e.fgMultiplierAllowed(2)&&!e.fgMultiplierAllowed(3)&&h.fgMultiplierAllowed(3)&&!u.fgMultiplierAllowed(5));
  CHECK(!e.dualSr&&!m.dualSr&&h.dualSr);
  CHECK(unlimited().srTargetAllowed(3)&&unlimited().fgMultiplierAllowed(8));
  std::printf(fails?"%d failures\n":"all passed\n",fails);return fails?1:0;
}
