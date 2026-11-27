"use client";
import { ThemeProvider as Provider, useTheme } from "next-themes";
import { useEffect,useState, type ReactNode } from "react";
import { Moon, Sun } from "lucide-react";
import { Button } from "@/components/ui/button";
export function ThemeProvider({children}:{children:ReactNode}) {
 return <Provider attribute="class" defaultTheme="system" enableSystem disableTransitionOnChange>{children}</Provider>;
}
export function ThemeToggle(){
 const {resolvedTheme,setTheme}=useTheme();
 const [mounted,setMounted]=useState(false);
 useEffect(()=>setMounted(true),[]);
 const dark=mounted&&resolvedTheme==="dark";
 return <Button type="button" variant="outline" size="icon" aria-label={dark?"Switch to light mode":"Switch to dark mode"} title={dark?"Light mode":"Dark mode"} disabled={!mounted} onClick={()=>setTheme(dark?"light":"dark")}>{dark?<Sun size={17}/>:<Moon size={17}/>}</Button>;
}
