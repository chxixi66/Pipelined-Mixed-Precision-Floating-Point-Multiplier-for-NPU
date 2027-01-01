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
<img width="525" height="272" alt="7acdcbc188d13d1ba4aba81ed7929041" src="https://github.com/user-attachments/assets/c53b23ac-df01-461e-9022-c8941760cb94" />
<img width="1280" height="455" alt="fmul_orig" src="https://github.com/user-attachments/assets/febaec06-953f-4931-8ddf-5795a3153107" />

- fmul_VPU: 9 modes
<img width="855" height="171" alt="6561f78cab6ffb93aafc063caf4c7488" src="https://github.com/user-attachments/assets/77438494-21e7-44bb-b50b-5ca7e906fcff" />
<img width="3837" height="1108" alt="fmul_vpu" src="https://github.com/user-attachments/assets/93705dc0-1a06-4427-a0a9-835720c02f2f" />

- fmul_MPU: backpressure
<img width="1107" height="198" alt="5a86817dffcd50dbe068f9f5feb54525" src="https://github.com/user-attachments/assets/a0d63aed-70e6-4981-839c-341e19b374ef" />
<img width="3205" height="1089" alt="fmul_mpu" src="https://github.com/user-attachments/assets/1490ec86-1ffd-4479-8426-9096d0655933" />

## data_buffer:
- poly mode:
<img width="720" height="221" alt="image" src="https://github.com/user-attachments/assets/fd5a0582-e894-4449-8c54-cd94a09ef82c" />

- div/sqrt mode:
<img width="790" height="341" alt="image" src="https://github.com/user-attachments/assets/7527dcd5-b3eb-4942-b167-30c6019e7317" />
<img width="1010" height="289" alt="image" src="https://github.com/user-attachments/assets/a7da1cf8-b4a2-45de-9787-a9bb05ed1bf6" />



