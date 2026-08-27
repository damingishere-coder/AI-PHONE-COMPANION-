import type { Metadata } from 'next';
import { Noto_Sans_SC, Noto_Serif_SC } from 'next/font/google';
import './globals.css';

const tayaSans = Noto_Sans_SC({
  variable: '--font-taya-sans',
  subsets: ['latin'],
});

const tayaSerif = Noto_Serif_SC({
  variable: '--font-taya-serif',
  subsets: ['latin'],
});

export const metadata: Metadata = {
  title: 'Taya · 网页验证台',
  description: '用于快速验证 Taya 人格、关系、记忆和通话流程的静音网页原型。',
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="zh-CN">
      <body
        className={`${tayaSans.variable} ${tayaSerif.variable} antialiased`}
      >
        {children}
      </body>
    </html>
  );
}
