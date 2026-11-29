#ifndef TIMER_INTC_H
#define TIMER_INTC_H

#include <stdint.h>

/* Timer register addresses */
#define MTIME_LO       0x8200
#define MTIME_HI       0x8202
#define MTIMECMP_LO    0x8204
#define MTIMECMP_HI    0x8206
#define PRESCALE       0x8208
#define TIMER_CTRL     0x820A

/* Timer control bits */
#define TIMER_EN       (1U << 0)

/* Interrupt controller register addresses */
#define INTC_PENDING   0x8300
#define INTC_ENABLE    0x8302
#define INTC_TRIGGER   0x8304
#define INTC_CLAIM     0x8306

/* Interrupt trigger modes */
#define INTC_LEVEL     0
#define INTC_EDGE      1

/* Interrupt source numbers */
#define IRQ_UART_RX    0
#define IRQ_UART_TX    1
#define IRQ_GPIO       2

#endif