"use client";
import {useFormStatus} from "react-dom";
import * as React from "react";
import { Slot } from "@radix-ui/react-slot";
import { cva, type VariantProps } from "class-variance-authority";
import { cn } from "@/lib/utils";
export const buttonVariants = cva("inline-flex items-center justify-center gap-2 whitespace-nowrap rounded-lg text-sm font-semibold transition-colors focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-ring disabled:pointer-events-none disabled:opacity-50", {
  variants: { variant:{default:"bg-primary text-primary-foreground hover:opacity-90",outline:"border border-border bg-background hover:bg-accent",ghost:"hover:bg-accent",secondary:"bg-secondary text-secondary-foreground hover:opacity-90"},size:{default:"h-10 px-4",sm:"h-9 px-3",lg:"h-12 px-6",icon:"size-10"}},
  defaultVariants:{variant:"default",size:"default"}
});
export function Button({className,variant,size,asChild=false,disabled,type,...props}: React.ComponentProps<"button"> & VariantProps<typeof buttonVariants> & {asChild?:boolean}) {
  const {pending}=useFormStatus();
  const busy=!asChild&&pending&&(type===undefined||type==="submit");
  const Comp=asChild?Slot:"button";
  return <Comp {...(!asChild?{type,disabled:disabled||busy,"aria-busy":busy||undefined,"data-form-pending":busy?"true":undefined}:{type,disabled})} data-slot="button" className={cn(buttonVariants({variant,size,className}))} {...props}/>;
}
