import AppKit

@main private struct Main {
    @MainActor static func main() {
        let root=NSView(frame:CGRect(x:0,y:0,width:200,height:200))
        let branch=NSView(frame:CGRect(x:0,y:0,width:40,height:20))
        let inner=NSView(frame:CGRect(x:0,y:0,width:10,height:10))
        let localPeer=NSView(frame:CGRect(x:10,y:0,width:10,height:10))
        let peer=NSView(frame:CGRect(x:100,y:0,width:40,height:30))
        for view in [branch,inner,localPeer,peer] {view.translatesAutoresizingMaskIntoConstraints=false}
        root.addSubview(branch);root.addSubview(peer);branch.addSubview(inner);branch.addSubview(localPeer)
        let cross=inner.widthAnchor.constraint(equalTo:peer.widthAnchor)
        let reverse=peer.heightAnchor.constraint(equalTo:inner.heightAnchor)
        let guide=inner.safeAreaLayoutGuide.widthAnchor.constraint(equalTo:peer.widthAnchor)
        let local=inner.widthAnchor.constraint(equalTo:localPeer.widthAnchor)
        let own=branch.heightAnchor.constraint(equalToConstant:20)
        let unaffected=peer.heightAnchor.constraint(equalToConstant:30)
        NSLayoutConstraint.activate([cross,reverse,guide,local,own,unaffected])
        precondition(root.constraints.count==3 && branch.constraints.count==2)
        branch.removeFromSuperviewWithoutNeedingDisplay()
        precondition(root.constraints.isEmpty && branch.constraints.count==2)
        precondition(!cross.isActive && !reverse.isActive && !guide.isActive)
        precondition(local.isActive && own.isActive && unaffected.isActive)
        let other=NSView(frame:root.frame);other.addSubview(branch)
        precondition(root.constraints.isEmpty && other.constraints.isEmpty && branch.constraints.count==2)

        weak var released:NSView?
        var held:NSLayoutConstraint?
        autoreleasepool {
            let child=NSView(frame:CGRect(x:0,y:0,width:10,height:10))
            child.translatesAutoresizingMaskIntoConstraints=false
            root.addSubview(child);released=child
            held=child.widthAnchor.constraint(equalTo:peer.widthAnchor)
            held!.isActive=true
            precondition(root.constraints.count==1)
            child.removeFromSuperview()
            precondition(root.constraints.isEmpty && !held!.isActive)
        }
        precondition(released==nil)
        // The remembered constraint has native unsafe item references. The
        // owner must remove it before teardown, so later layout never sends
        // a message to its released first item.
        root.needsLayout=true;root.layoutSubtreeIfNeeded()
        precondition(root.constraints.isEmpty)
        held=nil
        fputs("CONSTRAINT SUBTREE DETACH GUIDE OWNERSHIP REPARENT TEARDOWN LAYOUT PASS\n",stderr)
    }
}
