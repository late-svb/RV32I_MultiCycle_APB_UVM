# RV32I Multi-Cycle CPU + APB Bus + UVM Verification

RISC-V RV32I 명령어를 실행하는 Multi-Cycle CPU를 SystemVerilog로 설계하고, AMBA APB 버스로 메모리와 연결한 뒤 UVM으로 검증한 4인 팀 프로젝트입니다. C로 작성한 누적합 프로그램을 기계어로 바꿔 실행하고, 결과가 APB 버스를 거쳐 메모리에 저장되는 것까지 확인했습니다.

| 핵심 결과 | |
| --- | --- |
| UVM 랜덤 검증 (CPU 단독, R/I-Type 19개 명령어) | **1,000,000회 PASS, FAIL 0** |
| Functional Coverage | **100%** |
| 누적합 프로그램 (1 + 2 + … + 10) | **55**가 APB를 거쳐 메모리에 저장 |

| 담당 | 내용 |
| --- | --- |
| **이도성** | **APB Bus 연동: 메모리 주소 배치, CPU와 APB Requester 연결, 발표 자료의 APB 파트 작성** |
| 김도현, 김종윤, 김민 | Multi-Cycle CPU 설계, UVM 검증 환경 구축, 누적합 프로그램 검증 |

> 📑 발표 자료: [Project_RV32I_MC.pdf](docs/Project_RV32I_MC.pdf)

## 전체 구조

[![APB Integration](docs/apb_integration.png)](docs/apb_integration.png)

1. **CPU** — Instruction ROM에서 명령어를 읽어 FETCH → DECODE → EXECUTE → MEM → WB 순서로 실행합니다. 명령어마다 필요한 단계만 거칩니다.
2. **APB Requester (담당)** — Load/Store 명령어의 메모리 요청을 APB 전송으로 바꿉니다.
3. **APB Completer (메모리)** — 데이터를 저장하거나 읽어 돌려줍니다.

## CPU 설계 (팀원 담당)

[![CPU Datapath](docs/cpu_datapath.png)](docs/cpu_datapath.png)

| 구분 | 내용 |
| --- | --- |
| ISA | RV32I (R, I, IL, S, B, U, J 타입) |
| 구조 | Multi-Cycle (FETCH → DECODE → EXECUTE → MEM → WB) |
| 레지스터 | x0~x31 (x0는 항상 0) |

### CPU I/O

| 포트 | 비트 | 설명 |
| --- | --- | --- |
| `instr_code` | 32 | 실행할 명령어 |
| `instr_addr` | 32 | PC (명령어 주소) |
| `bus_addr` | 32 | ALU 결과 (메모리 주소) |
| `bus_wdata` | 32 | 저장할 데이터 (주로 rs2) |
| `bus_we` | 1 | 쓰기 / 읽기 |
| `transfer` | 1 | APB Requester로 전송 요청 |
| `ready` | 1 | APB 전송 완료 |
| `itype` | 3 | 접근 단위 (Byte / Half / Word) |

### Multi-Cycle CPU FSM

[![MC FSM](docs/mc_fsm.png)](docs/mc_fsm.png)

| 상태 | 동작 |
| --- | --- |
| FETCH | PC로 명령어 Fetch (`pc_en = 1`) |
| DECODE | 명령어 해석 및 레지스터 읽기 |
| EXECUTE | ALU 연산, 주소 계산, 분기 판단. R/I/U/J/B 타입은 여기서 완료 |
| MEM | S/IL 타입의 메모리 접근. APB `ready`가 올 때까지 대기 |
| WB | Load 결과를 레지스터에 저장 (IL 타입) |

명령어마다 필요한 단계만 거칩니다. R 타입은 3클럭이고, Load는 5단계이며 MEM에서 APB 전송(3클럭)을 기다려 모두 7클럭이 걸립니다.

[![Single vs Multi](docs/single_vs_multi.png)](docs/single_vs_multi.png)

## APB Bus 연동 (담당: 이도성)

수업에서 배운 APB 구조를 바탕으로, 팀에서 설계한 Multi-Cycle CPU에 맞게 응용했습니다.

```
CPU ── transfer, 주소, 데이터 ──▶ APB Requester ── PSEL, PENABLE ──▶ 메모리
    ◀────── ready, 읽은 값 ──────               ◀── PREADY, PRDATA ──
```

### ① 메모리 주소 배치

주소 상위 4비트만 보고 접근할 장치를 고르도록 영역을 나눴습니다.

| 주소 | 장치 | 상태 |
| --- | --- | --- |
| `0x1000_0000 ~ 0x1000_FFFF` | 메모리 (`PSEL0`) | 구현. 영역은 64 KB, 실제 메모리는 512바이트(32비트 × 128) |
| `0x2000_0000 ~` | GPI, GPO, GPIO, FND, UART 등 (`PSEL1~6`) | 확장용으로 비워 둔 영역 |

### ② CPU와 APB Requester 연결

CPU는 MEM 상태에서 `transfer`로 전송을 요청하고, `ready`가 올 때까지 그 상태에서 기다립니다. Requester는 세 상태로 전송을 처리합니다.

[![APB FSM](docs/apb_fsm.png)](docs/apb_fsm.png)

| 상태 | 동작 |
| --- | --- |
| IDLE | `transfer`가 들어오면 주소, 데이터, 쓰기 여부를 레지스터에 저장 |
| SETUP | 주소로 장치를 골라 `PSEL` 출력 |
| ACCESS | `PENABLE` 출력, `PREADY`가 오면 CPU에 `ready`를 전달하고 IDLE로 복귀 |

CPU의 `bus_addr`는 요청한 다음 클럭에 다른 값으로 바뀔 수 있습니다(아래 파형에서 `1000_0000` → `2234_5678`). Requester가 IDLE에서 저장한 값을 내보내므로, 전송이 끝날 때까지 `PADDR`와 `PWDATA`가 유지됩니다.

### ③ 전송 타이밍

| Write | Read |
| --- | --- |
| [![](docs/apb_timing_write.png)](docs/apb_timing_write.png) | [![](docs/apb_timing_read.png)](docs/apb_timing_read.png) |

SETUP 1클럭, ACCESS 1클럭으로 대기 없이(Zero-Wait) 전송을 마칩니다.

### ④ 쓰기 / 읽기 결과

`0x1000_0000`에 `0x1234_5678`을 쓰고 다시 읽어, 같은 값이 레지스터까지 돌아오는 것을 파형으로 확인할 수 있습니다.

[![APB Write Read](docs/simulation/apb_write_read.png)](docs/simulation/apb_write_read.png)

## UVM 검증 (팀원 담당)

### 테스트벤치 구조

[![UVM Architecture](docs/uvm_architecture.png)](docs/uvm_architecture.png)

| 컴포넌트 | 역할 |
| --- | --- |
| `rv32i_seq_item` | 제약 조건으로 유효한 R/I-Type `instr_code`(opcode, funct3, funct7)를 무작위 생성 |
| `rv32i_sequence` | 랜덤 트랜잭션 1,000,000개 생성 |
| `shift_test_sequence` | Shift 명령어 집중 검증 시퀀스 |
| `rv32i_driver` | `instr_code`를 DUT에 인가 |
| `rv32i_monitor` | 명령어 실행 결과와 제어 신호(`rf_we`, 레지스터 값 등) 관찰 |
| `rv32i_scoreboard` | 참조 모델로 계산한 기대값과 DUT 결과 비교 |
| `rv32i_coverage` | 명령어, Edge Case, x0 쓰기 커버리지 측정 |

### 검증 시나리오

| 시나리오 | 검증 목적 | 기대 결과 |
| --- | --- | --- |
| Reset | 초기 상태 확인 | Reset 동안 `rf_we = 0`, 해제 후 `instr_addr = 0`부터 동작 |
| R-Type Arithmetic / Logic | ADD, SUB, AND, OR, XOR | 기대값과 일치 |
| R-Type Shift | SLL, SRL, SRA | 기대값과 일치 |
| R-Type Compare | SLT, SLTU | 조건에 따라 0 또는 1 |
| R-Type Edge Case | Shift 경계값 | `rs2[4:0] = 0, 31`에서 정상 연산 |
| I-Type Arithmetic | ADDI, SLTI, SLTIU, XORI, ORI, ANDI | 기대값과 일치 |
| I-Type Shift | SLLI, SRLI, SRAI | 기대값과 일치 |
| I-Type Edge Case | 즉시값·shamt 경계값 | `imm = -2048, -1, 0, 1, 2047`, `shamt = 0, 31`에서 정상 동작 |
| x0 Write Protection | x0 쓰기 보호 | `rd = x0` 쓰기 후에도 0 유지 |

### 결과

[![UVM Console](docs/uvm_console_result.png)](docs/uvm_console_result.png)

```
[COV] Overall              = 100.0%
[COV] Instruction Coverage = 100.0%
[COV] Edge Case Coverage   = 100.0%
[COV] x0 Coverage          = 100.0%
[SCB] R/I PASS count = 1000000
[SCB] R/I FAIL count = 0
UVM_ERROR : 0
UVM_FATAL : 0
```

전체 로그: [uvm_run_summary.log](docs/uvm_run_summary.log)

| Reset / XOR | SUB / ADDI | SRL / SRLI |
| --- | --- | --- |
| [![](docs/simulation/uvm_reset_xor.png)](docs/simulation/uvm_reset_xor.png) | [![](docs/simulation/uvm_sub_addi.png)](docs/simulation/uvm_sub_addi.png) | [![](docs/simulation/uvm_srl_srli.png)](docs/simulation/uvm_srl_srli.png) |

## 누적합 프로그램 실행 (팀원 담당)

[![SW](docs/sw_weighted_sum.png)](docs/sw_weighted_sum.png)

- `a`와 `sum`을 0으로 초기화하고, `a`를 1씩 늘리며 `sum`에 더하는 C 코드를 RV32I 어셈블리와 Hex로 변환해 Instruction ROM에 넣었습니다.
- 지역 변수는 스택 프레임(`0x1000_0xxx`)에 저장되므로 모든 Load/Store가 APB 버스를 거쳐 BRAM에 접근합니다.

| FSM 상태 전이 / 변수 초기화 | ALU 연산 / APB 핸드셰이크 |
| --- | --- |
| [![](docs/simulation/sum_fsm_init.png)](docs/simulation/sum_fsm_init.png) | [![](docs/simulation/sum_apb_handshake.png)](docs/simulation/sum_apb_handshake.png) |
| **메모리 갱신 (a: 0→1→2, sum: 0→1→3)** | **최종 결과 (`dmem[122] = 55`)** |
| [![](docs/simulation/sum_memory_update.png)](docs/simulation/sum_memory_update.png) | [![](docs/simulation/sum_final_55.png)](docs/simulation/sum_final_55.png) |

## 트러블슈팅 (팀원 담당)

### Shift 명령어에서 Scoreboard FAIL 발생

[![Shift Fail](docs/troubleshooting/shift_fail.png)](docs/troubleshooting/shift_fail.png)

- **현상:** 랜덤 테스트에서 Shift 계열 명령어만 FAIL 발생 (PASS 996,568 / FAIL 3,433)
- **원인:** ALU가 R-Type Shift에서 `rs2` 32비트 전체를 이동량으로 사용함. RV32I는 32비트 연산이라 이동량은 0~31이며, 이를 표현하는 하위 5비트 `rs2[4:0]`만 사용해야 함
- **해결:** Shift 연산의 이동량을 `rs2[4:0]`로 제한

```systemverilog
4'b0_001: alu_result = rs1 << rs2[4:0];             // sll
4'b0_101: alu_result = rs1 >> rs2[4:0];             // srl
4'b1_101: alu_result = $signed(rs1) >>> rs2[4:0];   // sra
```

[![Shift Fix](docs/troubleshooting/shift_fix.png)](docs/troubleshooting/shift_fix.png)

| Before | After |
| --- | --- |
| PASS 996,568 / FAIL 3,433 | PASS 1,000,000 / FAIL 0 |

## 한계 및 개선 방향

- UVM 검증은 CPU의 R/I-Type 연산이 대상이라 APB 버스와 메모리 접근은 포함하지 않습니다. 전체 시스템 검증으로 넓힐 계획입니다.
- 읽기는 항상 32비트 단위입니다. `LB`, `LH`의 바이트 선택과 부호 확장은 구현하지 않았습니다.
- 확장 영역에 GPI, GPO 등 주변장치를 추가할 수 있습니다.

<details>
<summary><b>디렉터리 구조 / 실행 방법</b></summary>

```
RV32I_MultiCycle_APB_UVM/
├── Makefile                  # VCS 컴파일 / 실행 / Verdi
├── rtl/
│   ├── pkg/rv32i_pkg.sv      # opcode, 명령어 enum
│   ├── define.svh
│   ├── rv32i_cpu.sv          # rv32i_top, rv32i_cpu
│   ├── control_unit.sv       # Multi-Cycle FSM
│   ├── datapath.sv           # reg_file, alu, imm_extend, program_counter
│   ├── instruction_rom.sv
│   ├── apb_requester.sv      # APB Requester FSM, address_decoder, apb_mux
│   ├── apb_ram.sv            # APB Completer (BRAM)
│   ├── data_memory.sv
│   └── rom_code*.mem         # 테스트 프로그램 (Hex)
├── tb/
│   └── tb_rv32i.sv           # interface, UVM components, top testbench
└── docs/
    ├── simulation/
    ├── troubleshooting/
    └── uvm_run_summary.log
```

Synopsys VCS와 Verdi를 사용했습니다.

```bash
make run     # files.f 생성 후 VCS 컴파일
make simv    # 시뮬레이션 실행
make verdi   # 파형 확인
make clean
```

기본 ROM(`rom_code_apb_ram.mem`)은 APB 쓰기/읽기 프로그램입니다. 누적합 프로그램(`rom_code_ex1.mem`)을 APB 버스에서 실행하려면 `instruction_rom.sv`의 파일 이름을 바꾸고, 첫 명령어 `20000113`을 `10000137`, `20010113` 두 줄로 바꿔 스택을 메모리 영역으로 옮겨야 합니다.

</details>

## 개발 환경

SystemVerilog · UVM 1.2 · Synopsys VCS / Verdi · Xilinx Vivado · RISC-V RV32I
