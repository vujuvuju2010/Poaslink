#ifndef STM32F427_H
#define STM32F427_H

#include <stdint.h>

/* RCC - Reset and Clock Control */
#define RCC_BASE            0x40023800
#define RCC_CR              (*(volatile uint32_t*)(RCC_BASE + 0x00))
#define RCC_PLLCFGR         (*(volatile uint32_t*)(RCC_BASE + 0x04))
#define RCC_CFGR            (*(volatile uint32_t*)(RCC_BASE + 0x08))
#define RCC_AHB1ENR         (*(volatile uint32_t*)(RCC_BASE + 0x30))
#define RCC_AHB2ENR         (*(volatile uint32_t*)(RCC_BASE + 0x34))
#define RCC_APB1ENR         (*(volatile uint32_t*)(RCC_BASE + 0x40))
#define RCC_APB2ENR         (*(volatile uint32_t*)(RCC_BASE + 0x44))

/* GPIO Base Addresses */
#define GPIOA_BASE          0x40020000
#define GPIOB_BASE          0x40020400
#define GPIOC_BASE          0x40020800
#define GPIOD_BASE          0x40020C00
#define GPIOE_BASE          0x40021000

/* GPIO Register Offsets */
#define GPIO_MODER          0x00
#define GPIO_OTYPER         0x04
#define GPIO_OSPEEDR        0x08
#define GPIO_PUPDR          0x0C
#define GPIO_IDR            0x10
#define GPIO_ODR            0x14
#define GPIO_BSRR           0x18
#define GPIO_LCKR           0x1C
#define GPIO_AFRL           0x20
#define GPIO_AFRH           0x24

/* GPIO Structure */
typedef struct {
    volatile uint32_t MODER;
    volatile uint32_t OTYPER;
    volatile uint32_t OSPEEDR;
    volatile uint32_t PUPDR;
    volatile uint32_t IDR;
    volatile uint32_t ODR;
    volatile uint32_t BSRR;
    volatile uint32_t LCKR;
    volatile uint32_t AFRL;
    volatile uint32_t AFRH;
} GPIO_TypeDef;

#define GPIOA ((GPIO_TypeDef*)GPIOA_BASE)
#define GPIOB ((GPIO_TypeDef*)GPIOB_BASE)
#define GPIOC ((GPIO_TypeDef*)GPIOC_BASE)
#define GPIOD ((GPIO_TypeDef*)GPIOD_BASE)
#define GPIOE ((GPIO_TypeDef*)GPIOE_BASE)

/* USART */
#define USART1_BASE         0x40011000
#define USART_SR            0x00
#define USART_DR            0x04
#define USART_BRR           0x08
#define USART_CR1           0x0C

typedef struct {
    volatile uint32_t SR;
    volatile uint32_t DR;
    volatile uint32_t BRR;
    volatile uint32_t CR1;
    volatile uint32_t CR2;
    volatile uint32_t CR3;
    volatile uint32_t GTPR;
} USART_TypeDef;

#define USART1 ((USART_TypeDef*)USART1_BASE)

/* I2C */
#define I2C1_BASE           0x40005400
#define I2C2_BASE           0x40005800
#define I2C3_BASE           0x40005C00
#define I2C_CR1             0x00
#define I2C_CR2             0x04
#define I2C_OAR1            0x08
#define I2C_DR              0x10
#define I2C_SR1             0x14
#define I2C_SR2             0x18
#define I2C_CCR             0x1C
#define I2C_TRISE           0x20

typedef struct {
    volatile uint32_t CR1;
    volatile uint32_t CR2;
    volatile uint32_t OAR1;
    volatile uint32_t OAR2;
    volatile uint32_t DR;
    volatile uint32_t SR1;
    volatile uint32_t SR2;
    volatile uint32_t CCR;
    volatile uint32_t TRISE;
} I2C_TypeDef;

#define I2C1 ((I2C_TypeDef*)I2C1_BASE)
#define I2C2 ((I2C_TypeDef*)I2C2_BASE)
#define I2C3 ((I2C_TypeDef*)I2C3_BASE)

/* SPI */
#define SPI1_BASE           0x40013000
#define SPI2_BASE           0x40003800
#define SPI3_BASE           0x40003C00
#define SPI_CR1             0x00
#define SPI_CR2             0x04
#define SPI_SR              0x08
#define SPI_DR              0x0C

typedef struct {
    volatile uint32_t CR1;
    volatile uint32_t CR2;
    volatile uint32_t SR;
    volatile uint32_t DR;
    volatile uint32_t CRCPR;
    volatile uint32_t RXCRCR;
    volatile uint32_t TXCRCR;
} SPI_TypeDef;

#define SPI1 ((SPI_TypeDef*)SPI1_BASE)
#define SPI2 ((SPI_TypeDef*)SPI2_BASE)
#define SPI3 ((SPI_TypeDef*)SPI3_BASE)

/* TIM - Timers */
#define TIM1_BASE           0x40010000
#define TIM2_BASE           0x40000000
#define TIM7_BASE           0x40001400
#define TIM_CR1             0x00
#define TIM_DIER            0x0C
#define TIM_SR              0x10
#define TIM_CNT             0x24
#define TIM_PSC             0x28
#define TIM_ARR             0x2C
#define TIM_CCR1            0x34
#define TIM_CCR2            0x38
#define TIM_CCR3            0x3C
#define TIM_CCR4            0x40
#define TIM_CCMR1           0x18
#define TIM_CCMR2           0x1C
#define TIM_CCER            0x20
#define TIM_BDTR            0x44

typedef struct {
    volatile uint32_t CR1;
    volatile uint32_t CR2;
    volatile uint32_t SMCR;
    volatile uint32_t DIER;
    volatile uint32_t SR;
    volatile uint32_t EGR;
    volatile uint32_t CCMR1;
    volatile uint32_t CCMR2;
    volatile uint32_t CCER;
    volatile uint32_t CNT;
    volatile uint32_t PSC;
    volatile uint32_t ARR;
    volatile uint32_t RCR;
    volatile uint32_t CCR1;
    volatile uint32_t CCR2;
    volatile uint32_t CCR3;
    volatile uint32_t CCR4;
    volatile uint32_t BDTR;
    volatile uint32_t DCR;
    volatile uint32_t DMAR;
} TIM_TypeDef;

#define TIM1 ((TIM_TypeDef*)TIM1_BASE)
#define TIM2 ((TIM_TypeDef*)TIM2_BASE)
#define TIM7 ((TIM_TypeDef*)TIM7_BASE)

/* NVIC - Nested Vectored Interrupt Controller */
#define NVIC_ISER0          (*(volatile uint32_t*)0xE000E100)
#define NVIC_ISER1          (*(volatile uint32_t*)0xE000E104)
#define NVIC_ICER0          (*(volatile uint32_t*)0xE000E180)
#define NVIC_ICER1          (*(volatile uint32_t*)0xE000E184)

/* System Control Block */
#define SCB_VTOR            (*(volatile uint32_t*)0xE000ED08)

/* Flash Interface */
#define FLASH_ACR           (*(volatile uint32_t*)0x40023C00)

/* Independent Watchdog (IWDG) */
#define IWDG_BASE           0x40003000
#define IWDG_KR             (*(volatile uint32_t*)(IWDG_BASE + 0x00))
#define IWDG_PR             (*(volatile uint32_t*)(IWDG_BASE + 0x04))
#define IWDG_RLR            (*(volatile uint32_t*)(IWDG_BASE + 0x08))
#define IWDG_SR             (*(volatile uint32_t*)(IWDG_BASE + 0x0C))

/* IWDG Key Values */
#define IWDG_KEY_RELOAD     0xAAAA
#define IWDG_KEY_ENABLE     0xCCCC
#define IWDG_KEY_WRITE      0x5555

#endif // STM32F427_H
