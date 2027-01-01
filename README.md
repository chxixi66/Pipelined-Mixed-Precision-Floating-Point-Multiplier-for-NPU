# Pipelined Mixed-Precision Floating-Point Multiplier for NPU

A pipelined mixed-precision SIMD floating-point multiplier designed for commercial NPU, implemented on SMIC 28HKE (28nm) process with a 700 MHz timing target. It includes two variants (VPU / MPU) with aggressive PPA optimization.

## Features

- Supports FP16 / BF16 / FP32 mixed-precision multiplication with round-to-nearest ties-to-even
- 3-stage pipeline optimized from 4-stage baseline via LZA (Leading-Zero Anticipation)
- Radix-4 Booth encoding + Karatsuba decomposition for area reduction
- MPU variant with elastic valid/ready handshake and backpressure support

## Variants

- VPU: Dual-lane SIMD datapath for high-throughput vector computation
- MPU: Single-lane vector-scalar datapath with system-level flow control

## PPA Results (VPU, vs baseline)
- Metric	      Improvement
- Pipeline stages    4 → 3
- Total cell area	-12.7%
- Dynamic power	    -3.76%

## Verification

- Bit-accurate C reference model, co-simulated with millions of random vectors
- Full coverage of corner cases: NaN, Inf, subnormal boundaries, rounding ties
- Line / toggle / condition / branch coverage closed for all 16 configurations

## Framework

- fmul_VPU_orig: 7 modes
![alt text](file:///c%3A/Users/24640/Documents/xwechat_files/wxid_haavlx7fwers12_f79f/temp/RWTemp/2027-01/9e20f478899dc29eb19741386f9343c8/7acdcbc188d13d1ba4aba81ed7929041.png)
![alt text](file:///c%3A/Users/24640/Desktop/FMUL_NPU/fmul_vpu_orig/fmul_orig.png)

- fmul_VPU: 9 modes
![alt text](file:///c%3A/Users/24640/Documents/xwechat_files/wxid_haavlx7fwers12_f79f/temp/RWTemp/2027-01/9e20f478899dc29eb19741386f9343c8/6561f78cab6ffb93aafc063caf4c7488.png)
![alt text](file:///c%3A/Users/24640/Desktop/FMUL_NPU/fmul_vpu/fmul_vpu.png)

- fmul_MPU: backpressure
![alt text](file:///c%3A/Users/24640/Documents/xwechat_files/wxid_haavlx7fwers12_f79f/temp/RWTemp/2027-01/9e20f478899dc29eb19741386f9343c8/5a86817dffcd50dbe068f9f5feb54525.png)
![alt text](file:///c%3A/Users/24640/Desktop/FMUL_NPU/fmul_mpu/fmul_mpu.png)