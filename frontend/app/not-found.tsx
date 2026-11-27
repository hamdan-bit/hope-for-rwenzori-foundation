import Link from "next/link";
import { Button } from "@/components/ui/button";
export default function NotFound(){return <main id="main-content" className="container-shell py-24"><h1 className="display text-5xl">Page not found</h1><p className="mt-4 text-muted-foreground">The requested workspace or page is unavailable.</p><Button asChild className="mt-6"><Link href="/">Return home</Link></Button></main>}
