import java.nio.file.*;
import java.io.*;
import java.util.zip.*;
import org.objectweb.asm.*;

public class PatchProgress {
 public static void main(String[] args) throws Exception {
  String target="org/jdownloader/gui/views/downloads/columns/ProgressColumn.class";
  boolean patched=false;
  try(ZipInputStream in=new ZipInputStream(Files.newInputStream(Path.of(args[0])));
      ZipOutputStream out=new ZipOutputStream(Files.newOutputStream(Path.of(args[1])))) {
   ZipEntry e;
   while((e=in.getNextEntry())!=null) {
    byte[] data=in.readAllBytes();
    if(e.getName().equals(target)) {
     ClassReader reader=new ClassReader(data);
     ClassWriter writer=new ClassWriter(reader,0);
     reader.accept(new ClassVisitor(Opcodes.ASM8,writer){
      @Override public void visitEnd(){
       MethodVisitor m=super.visitMethod(Opcodes.ACC_PROTECTED,"getDefaultForeground","()Ljava/awt/Color;",null,null);
       m.visitCode();
       m.visitTypeInsn(Opcodes.NEW,"java/awt/Color");
       m.visitInsn(Opcodes.DUP);
       m.visitLdcInsn(0xff0046);
       m.visitMethodInsn(Opcodes.INVOKESPECIAL,"java/awt/Color","<init>","(I)V",false);
       m.visitInsn(Opcodes.ARETURN);m.visitMaxs(3,1);m.visitEnd();
       super.visitEnd();
      }
     },0);
     data=writer.toByteArray();patched=true;
    }
    ZipEntry n=new ZipEntry(e.getName());n.setTime(e.getTime());out.putNextEntry(n);out.write(data);out.closeEntry();
   }
  }
  if(!patched)throw new IllegalStateException("ProgressColumn not found");
  System.out.println("Added pink default foreground override only to download ProgressColumn.");
 }
}

