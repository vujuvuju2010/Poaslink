/* STM32F427 Register Definitions */

/* RCC - Reset and Clock Control */
.equ RCC_BASE,          0x40023800
.equ RCC_CR,            RCC_BASE + 0x00
.equ RCC_PLLCFGR,       RCC_BASE + 0x04
.equ RCC_CFGR,          RCC_BASE + 0x08
.equ RCC_AHB1ENR,       RCC_BASE + 0x30
.equ RCC_AHB2ENR,       RCC_BASE + 0x34
.equ RCC_APB1ENR,       RCC_BASE + 0x40
.equ RCC_APB2ENR,       RCC_BASE + 0x44

/* GPIO */
.equ GPIOA_BASE,        0x40020000
.equ GPIOB_BASE,        0x40020400
.equ GPIOC_BASE,        0x40020800
.equ GPIOD_BASE,        0x40020C00
.equ GPIOE_BASE,        0x40021000

.equ GPIO_MODER,        0x00
.equ GPIO_OTYPER,       0x04
.equ GPIO_OSPEEDR,      0x08
.equ GPIO_PUPDR,        0x0C
.equ GPIO_IDR,          0x10
.equ GPIO_ODR,          0x14
.equ GPIO_BSRR,         0x18
.equ GPIO_LCKR,         0x1C
.equ GPIO_AFRL,         0x20
.equ GPIO_AFRH,         0x24

/* USART */
.equ USART1_BASE,       0x40011000
.equ USART_SR,          0x00
.equ USART_DR,          0x04
.equ USART_BRR,         0x08
.equ USART_CR1,         0x0C

/* I2C */
.equ I2C1_BASE,         0x40005400
.equ I2C2_BASE,         0x40005800
.equ I2C3_BASE,         0x40005C00
.equ I2C_CR1,           0x00
.equ I2C_CR2,           0x04
.equ I2C_OAR1,          0x08
.equ I2C_DR,            0x10
.equ I2C_SR1,           0x14
.equ I2C_SR2,           0x18
.equ I2C_CCR,           0x1C
.equ I2C_TRISE,         0x20

/* SPI */
.equ SPI1_BASE,         0x40013000
.equ SPI2_BASE,         0x40003800
.equ SPI3_BASE,         0x40003C00
.equ SPI_CR1,           0x00
.equ SPI_CR2,           0x04
.equ SPI_SR,            0x08
.equ SPI_DR,            0x0C

/* TIM - Timers for PWM */
.equ TIM1_BASE,         0x40010000
.equ TIM2_BASE,         0x40000000
.equ TIM7_BASE,         0x40001400
.equ TIM_CR1,           0x00
.equ TIM_PSC,           0x28
.equ TIM_ARR,           0x2C
.equ TIM_CCR1,          0x34

/* NVIC - Nested Vectored Interrupt Controller */
.equ NVIC_ISER0,        0xE000E100
.equ NVIC_ICER0,        0xE000E180

/* System Control Block */
.equ SCB_VTOR,          0xE000ED08

/* Flash Interface */
.equ FLASH_ACR,         0x40023C00

/* Independent Watchdog (IWDG) */
.equ IWDG_BASE,         0x40003000
.equ IWDG_KR,           0x00
.equ IWDG_PR,           0x04
.equ IWDG_RLR,          0x08
.equ IWDG_SR,           0x0C
