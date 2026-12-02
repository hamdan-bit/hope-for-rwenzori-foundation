import type { Metadata } from "next";
import { ThemeProvider } from "@/components/theme";
import "./globals.css";
export const metadata:Metadata={title:{default:"Hope for Rwenzori Foundation",template:"%s | Hope for Rwenzori Foundation"},description:"Hope for Rwenzori Foundation development website and administrative workspace.",robots:{index:false,follow:false}};
export default function RootLayout({children}:{children:React.ReactNode}){
 return <html lang="en" suppressHydrationWarning><body><ThemeProvider><div className="hfrf-route-progress" aria-hidden="true"/><a href="#main-content" className="sr-only focus:not-sr-only focus:fixed focus:z-50 focus:bg-card focus:p-4">Skip to main content</a>{children}</ThemeProvider></body></html>;
}
