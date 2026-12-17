# RV32I Multi-Cycle CPU + APB Bus + UVM Verification

RISC-V RV32I 명령어를 실행하는 Multi-Cycle CPU를 SystemVerilog로 설계하고, AMBA APB 버스로 BRAM과 연결한 4인 팀 프로젝트(최종 프로젝트)입니다. UVM으로 CPU를 단독 검증해 <b>랜덤 테스트 1,000,000회 PASS / FAIL 0건, Functional Coverage 100%</b>를 달성했고, 누적합 프로그램(1 + 2 + … + 10)을 실행해 결과 **55**가 APB를 거쳐 RAM에 저장되는 것을 확인했습니다.

- **담당 (이도성):** APB Bus 연동 — APB Requester / Completer 설계, BRAM 메모리 맵(MMIO) 구성, APB 쓰기·읽기 동작 검증
- **팀원 (김도현, 김종윤, 김민):** Multi-Cycle CPU 설계, UVM 검증 환경 구축, 누적합 프로그램 검증

> 📑 발표 자료: [Project_RV32I_MC.pdf](docs/Project_RV32I_MC.pdf)

## System Overview

[![APB Integration](docs/apb_integration.png)](docs/apb_integration.png)

### System Flow

1. **Instruction ROM → CPU (Fetch)** — PC 주소로 명령어를 가져옵니다.
2. **CPU (Decode / Execute)** — Control Unit FSM이 명령어 종류에 맞춰 Datapath의 레지스터 파일, ALU, 즉시값 확장기를 제어합니다.
3. **CPU → APB Requester (Memory 접근)** — Load/Store 명령어는 MEM 상태에서 `transfer`, `bus_addr`, `bus_wdata`, `bus_we`, `itype`을 Requester에 전달하고 `ready`가 올 때까지 기다립니다.
4. **APB Requester → Completer** — 주소를 해독해 `PSEL`로 장치를 선택하고, SETUP → ACCESS 2단계로 APB 전송을 수행합니다.
5. **APB Completer (BRAM)** — 쓰기는 `itype`에 맞춰 Byte / Half-word / Word 단위로, 읽기는 32비트 Word 단위로 처리하며, `PREADY`, `PRDATA`로 응답합니다.

## 주요 기능

| 구분 | 내용 |
| --- | --- |
| ISA | RV32I (R, I, IL, S, B, U, J 타입) |
| CPU 구조 | Multi-Cycle (FETCH → DECODE → EXECUTE → MEM → WB) |
| 레지스터 | x0~x31 (x0는 항상 0) |
| 버스 | AMBA APB (Zero-Wait State, 2클럭 전송) |
| 메모리 맵 | `0x1000_0000 ~ 0x1000_FFFF` BRAM, `0x2000_0000 ~` 주변장치 확장 영역 |
| 검증 | UVM 1.2, 19개 R/I-Type 명령어 랜덤 검증 |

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

## 상태 머신

### Multi-Cycle CPU FSM

[![MC FSM](docs/mc_fsm.png)](docs/mc_fsm.png)

| 상태 | 동작 |
| --- | --- |
| FETCH | PC로 명령어 Fetch (`pc_en = 1`) |
| DECODE | 명령어 해석 및 레지스터 읽기 |
| EXECUTE | ALU 연산, 주소 계산, 분기 판단. R/I/U/J/B 타입은 여기서 완료 |
| MEM | S/IL 타입의 메모리 접근. APB `ready`가 올 때까지 대기 |
| WB | Load 결과를 레지스터에 저장 (IL 타입) |

### APB Bus FSM

[![APB FSM](docs/apb_fsm.png)](docs/apb_fsm.png)

| 상태 | 동작 |
| --- | --- |
| IDLE | CPU의 `transfer` 대기 |
| SETUP | `PSEL`, `PADDR`, `PWRITE`, `PWDATA` 출력 |
| ACCESS | `PENABLE = 1`, `PREADY`가 오면 전송 완료 후 IDLE 복귀 |

## 구현 상세

### ① Multi-Cycle CPU Datapath

[![CPU Datapath](docs/cpu_datapath.png)](docs/cpu_datapath.png)

- 명령어 하나를 여러 클럭에 나눠 실행해, 명령어마다 필요한 단계만 거치도록 했습니다. (R 타입은 3클럭, Load는 5클럭)
- 레지스터 파일에서 `x0`를 읽으면 항상 0을 돌려줘, `rd = x0`로 써도 값이 바뀌지 않습니다.

[![Single vs Multi](docs/single_vs_multi.png)](docs/single_vs_multi.png)

### ② APB Requester / Completer (담당)

[![Requester Completer](docs/apb_requester_completer.png)](docs/apb_requester_completer.png)

- **Requester**
  - Address Decoder: 주소 상위 비트로 접근할 장치를 판단해 `PSEL`을 활성화합니다.
  - apb_mux: 선택된 장치의 `PRDATA`, `PREADY`를 골라 CPU에 `rdata`, `ready`로 전달합니다.
- **Completer (Memory Mapping)**
  - `0x1000_0000 ~ 0x1000_FFFF`를 BRAM에 할당했습니다.
  - `0x2000_0000` 이후는 GPI, GPO, GPIO, FND, UART 같은 주변장치를 추가할 수 있도록 확장 영역으로 비워 두었습니다. (`PSEL0~6`)
  - `itype`으로 Byte / Half-word / Word 단위 쓰기를 제어합니다. 읽기는 항상 32비트 Word 전체를 돌려줍니다. (`LB`, `LH` 등의 바이트 선택과 부호 확장은 미구현)

| Write Timing | Read Timing |
| --- | --- |
| [![](docs/apb_timing_write.png)](docs/apb_timing_write.png) | [![](docs/apb_timing_read.png)](docs/apb_timing_read.png) |
| T1 SETUP: `PSEL`, `PADDR`, `PWRITE`, `PWDATA` 출력<br>T2 ACCESS: `PENABLE`, `PREADY`로 쓰기 완료 | T1 SETUP: `PSEL`, `PADDR`, `PWRITE = 0`<br>T2 ACCESS: `PENABLE`, `PRDATA`·`PREADY` 수신 |

### ③ 누적합 프로그램 (C → Assembly → Hex)

[![SW](docs/sw_weighted_sum.png)](docs/sw_weighted_sum.png)

- `a`와 `sum`을 0으로 초기화하고, `a`를 1씩 늘리며 `sum`에 더하는 C 코드를 RV32I 어셈블리와 Hex로 변환해 Instruction ROM에 넣었습니다.
- 지역 변수는 스택 프레임(`0x1000_0xxx`)에 저장되므로 모든 Load/Store가 APB 버스를 거쳐 BRAM에 접근합니다.
- 저장소의 `rom_code_ex1.mem`은 스택 시작 주소가 `0x200`인 버전입니다. APB 버스에서 실행하려면 스택을 BRAM 영역으로 옮겨야 하므로, 첫 명령어 `20000113`을 `10000137`, `20010113`(`sp = 0x1000_0200`) 두 줄로 바꿉니다.

[![Assembly MMIO](docs/assembly_mmio.png)](docs/assembly_mmio.png)

## UVM 테스트벤치 구조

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

## 결과

### UVM 검증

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

### APB 버스 쓰기 / 읽기

[![APB Flow](docs/apb_flow_scenario.png)](docs/apb_flow_scenario.png)

BRAM `0x1000_0000`번지에 `0x1234_5678`을 쓰고 다시 읽는 시나리오로 APB 동작을 확인했습니다.

| APB FSM | Write → Read |
| --- | --- |
| [![](docs/simulation/apb_fsm.png)](docs/simulation/apb_fsm.png) | [![](docs/simulation/apb_write_read.png)](docs/simulation/apb_write_read.png) |

### 누적합 실행 (1 + 2 + … + 10 = 55)

| FSM 상태 전이 / 변수 초기화 | ALU 연산 / APB 핸드셰이크 |
| --- | --- |
| [![](docs/simulation/sum_fsm_init.png)](docs/simulation/sum_fsm_init.png) | [![](docs/simulation/sum_apb_handshake.png)](docs/simulation/sum_apb_handshake.png) |
| **메모리 갱신 (a: 0→1→2, sum: 0→1→3)** | **최종 결과 (`dmem[122] = 55`)** |
| [![](docs/simulation/sum_memory_update.png)](docs/simulation/sum_memory_update.png) | [![](docs/simulation/sum_final_55.png)](docs/simulation/sum_final_55.png) |

## 트러블슈팅

### 1. Shift 명령어에서 Scoreboard FAIL 발생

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

## 디렉터리 구조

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

## 시뮬레이션

Synopsys VCS와 Verdi를 사용했습니다.

```bash
make run     # files.f 생성 후 VCS 컴파일
make simv    # 시뮬레이션 실행
make verdi   # 파형 확인
make clean
```

## 결론 및 고찰

- UVM 랜덤 테스트 1,000,000회에서 FAIL 0건, Instruction / Edge Case / x0 Coverage 100%를 달성했습니다.
- APB 버스를 통해 CPU 연산 결과가 RAM까지 전달되고, 누적합 결과 55가 저장되는 전체 흐름을 확인했습니다.
- 랜덤 검증과 Scoreboard 비교로 사람이 놓치기 쉬운 Shift 이동량 버그를 찾아낼 수 있었습니다.
- 개선 방향
  - 현재 UVM은 CPU의 R/I-Type 연산 중심이므로, APB Bus와 Memory Access를 포함한 전체 시스템 검증으로 확장
  - APB 확장 영역에 GPI, GPO 등 주변장치를 추가해 CPU부터 주변장치까지 이어지는 동작 검증

## 개발 환경

SystemVerilog · UVM 1.2 · Synopsys VCS / Verdi · Xilinx Vivado · RISC-V RV32I
